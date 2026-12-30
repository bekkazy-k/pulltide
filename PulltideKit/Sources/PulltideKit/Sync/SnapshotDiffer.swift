import Foundation

public struct NotificationEvent: Equatable, Sendable, Identifiable {
    public let id: String
    public let kind: NotificationKind
    public let title: String
    public let repository: String
    public let number: Int?
    public let author: String?
    public let runState: RunState?
    public let url: URL
}

public enum SnapshotDiffer {
    /// Events between two snapshots. Without a previous snapshot of the same user there are none.
    public static func events(from old: Snapshot?, to new: Snapshot, settings: AppSettings) -> [NotificationEvent] {
        guard let old, old.viewer == new.viewer else { return [] }
        var events: [NotificationEvent] = []

        // Old requests are compared before filters, so a changed setting creates no events.
        let oldRequests = Set((old.requestedFromMe + old.requested).map(\.id))
        for section in PullRequestGrouper.toReview(new, settings) where section.group != .updatedSinceReview {
            for pullRequest in section.pullRequests where !oldRequests.contains(pullRequest.id) {
                events.append(event(.reviewRequested, pullRequest))
            }
        }

        let oldMine = Dictionary(old.mine.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for pullRequest in new.mine {
            let before = oldMine[pullRequest.id]
            let isNewCommit = before?.headOid != pullRequest.headOid
            if pullRequest.ci == .failed, before?.ci != .failed || isNewCommit {
                events.append(event(.ciFailed, pullRequest))
            }
            guard let before, before.review != pullRequest.review else { continue }
            switch pullRequest.review {
            case .approved: events.append(event(.approved, pullRequest))
            case .changesRequested: events.append(event(.changesRequested, pullRequest))
            case .pending: break
            }
        }

        let oldRuns = Dictionary(old.runs.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for run in new.runs where run.trigger == .manual && run.state != .active {
            // A short run can start and finish between two updates.
            let finishedNow = oldRuns[run.id].map { $0.state == .active } ?? (run.updatedAt > old.fetchedAt)
            guard finishedNow, !settings.excludedRepositories.contains(run.repository) else { continue }
            events.append(NotificationEvent(
                id: run.id, kind: .manualRunFinished, title: run.workflow, repository: run.repository,
                number: nil, author: nil, runState: run.state, url: run.url
            ))
        }
        return events.filter { !settings.mutedNotifications.contains($0.kind) }
    }

    private static func event(_ kind: NotificationKind, _ pullRequest: PullRequest) -> NotificationEvent {
        NotificationEvent(
            id: "\(kind.rawValue):\(pullRequest.id):\(pullRequest.headOid)", kind: kind, title: pullRequest.title,
            repository: pullRequest.repository, number: pullRequest.number, author: pullRequest.author,
            runState: nil, url: pullRequest.url
        )
    }
}
