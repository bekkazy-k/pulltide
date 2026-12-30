import Foundation

public enum PullRequestGroup: String, CaseIterable, Sendable {
    case requestedFromMe, requestedFromTeam, updatedSinceReview
    case needsAction, readyToMerge, waitingForOthers
}

public struct PullRequestSection: Identifiable, Equatable, Sendable {
    public let group: PullRequestGroup
    public let pullRequests: [PullRequest]
    public var id: PullRequestGroup { group }
}

public enum PullRequestGrouper {
    /// Each PR appears once, in the first group that fits.
    public static func toReview(_ snapshot: Snapshot, _ settings: AppSettings) -> [PullRequestSection] {
        let direct = Set(snapshot.requestedFromMe.map(\.id))
        let myTeams = Set(snapshot.teams)
        let team = snapshot.requested.filter { pullRequest in
            guard !direct.contains(pullRequest.id) else { return false }
            // An empty match means a parent team was asked. Such a PR stays visible.
            let mine = myTeams.intersection(pullRequest.requestedTeams)
            return mine.isEmpty || !mine.isSubset(of: settings.hiddenTeams)
        }
        let candidates: [(PullRequestGroup, Bool, [PullRequest])] = [
            (.requestedFromMe, settings.showRequestedFromMe, snapshot.requestedFromMe),
            (.requestedFromTeam, settings.showRequestedFromTeam, team),
            (.updatedSinceReview, settings.showUpdatedSinceReview, snapshot.reviewed.filter(\.updatedSinceMyReview)),
        ]
        var used = Set<String>()
        return candidates.compactMap { group, isEnabled, pullRequests in
            guard isEnabled else { return nil }
            let visible = pullRequests
                .filter { !$0.isDraft && $0.author != snapshot.viewer && used.insert($0.id).inserted }
            return section(group, visible)
        }
    }

    public static func mine(_ snapshot: Snapshot, _ settings: AppSettings) -> [PullRequestSection] {
        let visible = snapshot.mine.filter { settings.showMyDrafts || !$0.isDraft }
        let groups = Dictionary(grouping: visible, by: group(ofMine:))
        return [PullRequestGroup.needsAction, .readyToMerge, .waitingForOthers].compactMap {
            section($0, groups[$0] ?? [])
        }
    }

    static func group(ofMine pullRequest: PullRequest) -> PullRequestGroup {
        if pullRequest.isDraft { return .waitingForOthers }
        if pullRequest.ci == .failed
            || pullRequest.mergeability == .conflicting
            || pullRequest.review == .changesRequested {
            return .needsAction
        }
        if pullRequest.review == .approved,
           pullRequest.mergeability == .clean,
           pullRequest.ci != .running {
            return .readyToMerge
        }
        return .waitingForOthers
    }

    /// Oldest PRs come first, because they have waited longest.
    private static func section(_ group: PullRequestGroup, _ pullRequests: [PullRequest]) -> PullRequestSection? {
        guard !pullRequests.isEmpty else { return nil }
        let sorted = pullRequests.sorted {
            $0.isDraft != $1.isDraft ? !$0.isDraft : $0.createdAt < $1.createdAt
        }
        return PullRequestSection(group: group, pullRequests: sorted)
    }
}
