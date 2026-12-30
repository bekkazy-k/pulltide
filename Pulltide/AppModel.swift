import AppKit
import Observation
import PulltideKit

@Observable
final class AppModel {
    private(set) var dashboard = Dashboard.empty
    private(set) var snapshot: Snapshot?
    private(set) var error: GitHubError?
    private(set) var skippedRepositories: [String] = []
    private(set) var isRefreshing = false
    private(set) var tokenOrigin: TokenOrigin?
    private(set) var saveFailed = false

    var settings: AppSettings {
        didSet {
            guard settings != oldValue else { return }
            if !isDemo {
                settings.save(to: .standard)
                ghPath.set(settings.ghPath)
            }
            rebuild()
        }
    }

    var tab: DashboardTab {
        didSet {
            if !isDemo { UserDefaults.standard.set(tab.rawValue, forKey: "tab") }
            markVisibleFailuresSeen()
        }
    }

    var isPopoverOpen = false {
        didSet {
            rebuild()
            if isPopoverOpen, !isDemo { refreshIfOlder(than: 10) }
        }
    }

    let isDemo: Bool
    let keychain = KeychainTokenSource(service: Bundle.main.bundleIdentifier ?? "Pulltide")
    let gh: GhTokenSource

    @ObservationIgnored private let ghPath = SharedPath()
    @ObservationIgnored private let tokens: TokenProvider
    @ObservationIgnored private let engine: SyncEngine
    @ObservationIgnored private let store: SnapshotStore
    @ObservationIgnored private let notifier: Notifier?
    @ObservationIgnored private var schedule = SyncSchedule()
    @ObservationIgnored private var seenFailures: Set<String> = []
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var refreshAgain = false

    init(isDemo: Bool) {
        self.isDemo = isDemo
        settings = isDemo ? AppSettings() : .load(from: .standard)
        tab = isDemo ? .myPRs : UserDefaults.standard.string(forKey: "tab").flatMap(DashboardTab.init) ?? .toReview
        let path = ghPath
        gh = GhTokenSource(customPath: { path.value })
        tokens = TokenProvider(sources: [gh, keychain])
        engine = SyncEngine(client: GitHubClient(tokens: tokens))
        store = SnapshotStore(directory: .applicationSupportDirectory.appending(path: "Pulltide"))
        notifier = isDemo ? nil : Notifier()
        ghPath.set(settings.ghPath)
    }

    func start() {
        if isDemo {
            snapshot = DemoData.snapshot(now: Date())
            rebuild()
            return
        }
        let state = store.load()
        snapshot = state.snapshot
        seenFailures = state.seenFailures
        rebuild()
        notifier?.requestPermission()
        loop = Task { [weak self] in
            while !Task.isCancelled {
                await self?.runDueUpdate()
                try? await Task.sleep(for: .seconds(5), tolerance: .seconds(1))
            }
        }
    }

    func refresh() {
        guard !isDemo else { return }
        // A request during an update is not lost: settings may have changed after it began.
        guard !isRefreshing else {
            refreshAgain = true
            return
        }
        Task { await update(.full) }
    }

    func markVisibleFailuresSeen() {
        guard isPopoverOpen, let keys = dashboard.unseenFailures[tab], !keys.isEmpty else { return }
        seenFailures.formUnion(keys)
        rebuild()
        save()
    }

    /// Reads the token again, for example after sign-in or a new `gh` path.
    func reloadToken() {
        Task {
            await tokens.invalidate()
            refresh()
        }
    }

    private func refreshIfOlder(than seconds: TimeInterval) {
        if Date().timeIntervalSince(schedule.lastFull ?? .distantPast) > seconds { refresh() }
    }

    private func runDueUpdate() async {
        let action = schedule.action(
            now: Date(), interval: TimeInterval(settings.refreshInterval), hasActiveRuns: !dashboard.activeRuns.isEmpty
        )
        await update(action)
    }

    private func update(_ action: SyncSchedule.Action) async {
        guard action != .none, !isRefreshing else { return }
        isRefreshing = true
        let outcome: SyncOutcome
        if action == .activeRuns, let snapshot {
            outcome = await engine.refreshActiveRuns(previous: snapshot)
            schedule.lastActive = Date()
        } else {
            outcome = await engine.refresh(previous: snapshot, settings: settings)
            schedule.lastFull = Date()
            skippedRepositories = outcome.skippedRepositories
        }
        tokenOrigin = await tokens.current()?.origin
        apply(outcome)
        isRefreshing = false
        if refreshAgain {
            refreshAgain = false
            refresh()
        }
    }

    private func apply(_ outcome: SyncOutcome) {
        schedule.lastError = outcome.error
        error = outcome.error
        guard let new = outcome.snapshot else { return }
        let events = SnapshotDiffer.events(from: snapshot, to: new, settings: settings)
        snapshot = new
        // A partial result can miss data, so old marks are removed only after a full success.
        if outcome.error == nil { seenFailures.formIntersection(new.failureKeys) }
        rebuild()
        // Save first: after a crash an event must not be reported twice.
        save()
        notifier?.deliver(events)
    }

    private func rebuild() {
        guard let snapshot else { return }
        func make() -> Dashboard {
            Dashboard(snapshot: snapshot, settings: settings, seen: seenFailures, now: Date())
        }
        var next = make()
        if isPopoverOpen, let keys = next.unseenFailures[tab], !keys.isEmpty {
            seenFailures.formUnion(keys)
            next = make()
        }
        if next != dashboard { dashboard = next }
    }

    private func save() {
        guard !isDemo else { return }
        do {
            try store.save(StoredState(snapshot: snapshot, seenFailures: seenFailures))
            saveFailed = false
        } catch {
            saveFailed = true
        }
    }
}

/// The token source reads the path from a background task.
nonisolated final class SharedPath: @unchecked Sendable {
    private let lock = NSLock()
    private var path = ""

    var value: String { lock.withLock { path } }
    func set(_ new: String) { lock.withLock { path = new } }
}
