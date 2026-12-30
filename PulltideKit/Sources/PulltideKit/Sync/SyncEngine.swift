import Foundation

public struct SyncOutcome: Sendable {
    /// Nil only when nothing was ever loaded.
    public var snapshot: Snapshot?
    public var error: GitHubError?
    /// Repositories whose runs could not be read. Their previous runs are kept.
    public var skippedRepositories: [String] = []
}

public actor SyncEngine {
    private let client: GitHubClient
    private let now: @Sendable () -> Date
    private static let parallelRequests = 6

    public init(client: GitHubClient, now: @escaping @Sendable () -> Date = { Date() }) {
        self.client = client
        self.now = now
    }

    /// Reads PRs, then runs. A failure in one part keeps the previous data of that part.
    public func refresh(previous: Snapshot?, settings: AppSettings) async -> SyncOutcome {
        let startedAt = now()
        let lists: PullRequestLists
        do {
            lists = try await client.pullRequestLists()
        } catch {
            return SyncOutcome(snapshot: previous, error: Self.gitHubError(error))
        }
        // Data of another account must not mix with this one.
        let previous = previous?.viewer == lists.viewer ? previous : nil
        let known = Dictionary(
            [previous?.mine, previous?.requested, previous?.requestedFromMe, previous?.reviewed]
                .compactMap { $0 }.joined().map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        func settle(_ list: [PullRequest]) -> [PullRequest] {
            list.map { $0.keepingMergeability(from: known[$0.id]) }
        }

        var snapshot = previous ?? Snapshot(viewer: lists.viewer, fetchedAt: startedAt)
        snapshot.mine = settle(lists.mine)
        snapshot.requestedFromMe = settle(lists.requestedFromMe)
        snapshot.requested = settle(lists.requested)
        snapshot.reviewed = settle(lists.reviewed)
        // Some tokens cannot read teams. Team filters are then not available, the rest works.
        if let teams = try? await client.teams() { snapshot.teams = teams }

        do {
            let monthAgo = startedAt.addingTimeInterval(-30 * 86400)
            snapshot.repositories = try await client.recentRepositories(since: monthAgo)
            let watched = settings.repositoriesToWatch(recent: snapshot.repositories)
            let result = try await runs(in: watched, snapshot: snapshot)
            snapshot.runs = result.runs
            snapshot.fetchedAt = startedAt
            return SyncOutcome(snapshot: snapshot, skippedRepositories: result.skipped)
        } catch {
            return SyncOutcome(snapshot: snapshot, error: Self.gitHubError(error))
        }
    }

    /// Reads only repositories with an active run.
    public func refreshActiveRuns(previous: Snapshot) async -> SyncOutcome {
        let active = Set(previous.runs.filter { $0.state == .active }.map(\.repository))
        guard !active.isEmpty else { return SyncOutcome(snapshot: previous) }
        do {
            let result = try await runs(in: active.sorted(), snapshot: previous)
            var snapshot = previous
            snapshot.runs = previous.runs.filter { !active.contains($0.repository) } + result.runs
            return SyncOutcome(snapshot: snapshot, skippedRepositories: result.skipped)
        } catch {
            return SyncOutcome(snapshot: previous, error: Self.gitHubError(error))
        }
    }

    private func runs(
        in repositories: [String], snapshot: Snapshot
    ) async throws -> (runs: [WorkflowRun], skipped: [String]) {
        let client = client
        let viewer = snapshot.viewer
        let loaded = try await Self.concurrentMap(repositories) { repository -> [WorkflowRun]? in
            do {
                return try await client.runs(repository: repository, actor: viewer)
            } catch GitHubError.http {
                // One repository without access must not hide the others.
                return nil
            }
        }
        var skipped: [String] = []
        var runs: [WorkflowRun] = []
        for (repository, result) in zip(repositories, loaded) {
            if let result {
                runs += result
            } else {
                skipped.append(repository)
                runs += snapshot.runs.filter { $0.repository == repository }
            }
        }
        let oldProgress = Dictionary(
            snapshot.runs.compactMap { run in run.progress.map { (run.id, $0) } }, uniquingKeysWith: { first, _ in first }
        )
        let completed = try await Self.concurrentMap(runs) { run in
            guard run.state == .active else { return run }
            var copy = run
            do {
                copy.progress = try await client.progress(of: run)
            } catch GitHubError.http {
                copy.progress = oldProgress[run.id]
            }
            return copy
        }
        return (completed, skipped)
    }

    /// Keeps the input order and limits parallel requests.
    private static func concurrentMap<Input: Sendable, Output: Sendable>(
        _ items: [Input], _ transform: @escaping @Sendable (Input) async throws -> Output
    ) async throws -> [Output] {
        try await withThrowingTaskGroup(of: (Int, Output).self) { group in
            var results = [Output?](repeating: nil, count: items.count)
            var next = 0
            func addNext() {
                guard next < items.count else { return }
                let index = next
                let item = items[index]
                group.addTask { (index, try await transform(item)) }
                next += 1
            }
            for _ in 0..<parallelRequests { addNext() }
            while let (index, output) = try await group.next() {
                results[index] = output
                addNext()
            }
            return results.compactMap { $0 }
        }
    }

    private static func gitHubError(_ error: any Error) -> GitHubError {
        error as? GitHubError ?? .invalidResponse(String(describing: error))
    }
}
