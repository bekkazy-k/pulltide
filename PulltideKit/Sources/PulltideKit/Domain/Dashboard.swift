import Foundation

public enum DashboardTab: String, CaseIterable, Sendable { case toReview, myPRs, actions }

public enum AttentionState: Sendable, Equatable {
    case none
    /// A run is in progress.
    case active
    /// A failure that the user has not seen yet.
    case failure
}

/// What the user sees: a snapshot after filters, groups and counters.
public struct Dashboard: Equatable, Sendable {
    public let toReview: [PullRequestSection]
    public let myPRs: [PullRequestSection]
    public let activeRuns: [WorkflowRun]
    public let finishedRuns: [WorkflowRun]
    /// Failure keys that the user has not seen, by tab.
    public let unseenFailures: [DashboardTab: Set<String>]
    public let badge: Int

    public static let empty = Dashboard(
        snapshot: Snapshot(viewer: "", fetchedAt: .distantPast), settings: AppSettings(), seen: [], now: .distantPast
    )

    public init(snapshot: Snapshot, settings: AppSettings, seen: Set<String>, now: Date) {
        toReview = PullRequestGrouper.toReview(snapshot, settings)
        myPRs = PullRequestGrouper.mine(snapshot, settings)

        let oldest = now.addingTimeInterval(-Double(settings.runPeriodHours) * 3600)
        let runs = snapshot.runs
            .filter { settings.runTriggers.contains($0.trigger) && !settings.excludedRepositories.contains($0.repository) }
            .map { $0.linked(to: snapshot.mine) }
        activeRuns = runs.filter { $0.state == .active }.sorted { $0.startedAt > $1.startedAt }
        finishedRuns = runs
            .filter { $0.state != .active && $0.startedAt >= oldest }
            .sorted { $0.updatedAt > $1.updatedAt }

        let failedPRs = myPRs.flatMap(\.pullRequests).filter { $0.ci == .failed }.map(\.failureKey)
        let failedRuns = finishedRuns.filter { $0.state == .failed }.map(\.id)
        unseenFailures = [
            .myPRs: Set(failedPRs).subtracting(seen),
            .actions: Set(failedRuns).subtracting(seen),
        ]

        func count(_ sections: [PullRequestSection], _ group: PullRequestGroup? = nil) -> Int {
            sections.filter { group == nil || $0.group == group }.reduce(0) { $0 + $1.pullRequests.count }
        }
        badge = (settings.countToReview ? count(toReview) : 0)
            + (settings.countNeedsAction ? count(myPRs, .needsAction) : 0)
            + (settings.countReadyToMerge ? count(myPRs, .readyToMerge) : 0)
    }

    public var attention: AttentionState {
        if unseenFailures.values.contains(where: { !$0.isEmpty }) { return .failure }
        return activeRuns.isEmpty ? .none : .active
    }

    /// The gray counter of a tab. Actions counts active runs only.
    public func count(_ tab: DashboardTab) -> Int {
        switch tab {
        case .toReview: toReview.reduce(0) { $0 + $1.pullRequests.count }
        case .myPRs: myPRs.reduce(0) { $0 + $1.pullRequests.count }
        case .actions: activeRuns.count
        }
    }

    public func unseenCount(_ tab: DashboardTab) -> Int { unseenFailures[tab]?.count ?? 0 }
}

extension Snapshot {
    /// Failures that still exist. Other seen keys can be forgotten, so a repeated failure is new again.
    public var failureKeys: Set<String> {
        Set(mine.filter { $0.ci == .failed }.map(\.failureKey))
            .union(runs.filter { $0.state == .failed }.map(\.id))
    }
}
