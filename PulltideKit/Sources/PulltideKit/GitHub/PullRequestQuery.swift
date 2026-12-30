import Foundation

struct PullRequestLists: Sendable, Equatable {
    var viewer: String
    var mine: [PullRequest]
    var requestedFromMe: [PullRequest]
    var requested: [PullRequest]
    var reviewed: [PullRequest]
}

extension GitHubClient {
    private static let pageLimit = 5

    private enum Search: String, CaseIterable {
        case mine = "is:pr is:open archived:false author:@me"
        case direct = "is:pr is:open archived:false draft:false user-review-requested:@me"
        case requested = "is:pr is:open archived:false draft:false review-requested:@me"
        case reviewed = "is:pr is:open archived:false draft:false reviewed-by:@me -author:@me"
    }

    func pullRequestLists() async throws -> PullRequestLists {
        let first: FirstPage = try await query(
            """
            query($mine: String!, $direct: String!, $requested: String!, $reviewed: String!) {
              viewer { login }
              mine: search(query: $mine, type: ISSUE, first: 50) { ...Page }
              direct: search(query: $direct, type: ISSUE, first: 50) { ...Page }
              requested: search(query: $requested, type: ISSUE, first: 50) { ...Page }
              reviewed: search(query: $reviewed, type: ISSUE, first: 50) { ...Page }
            }
            \(Self.fragments)
            """,
            variables: [
                "mine": Search.mine.rawValue,
                "direct": Search.direct.rawValue,
                "requested": Search.requested.rawValue,
                "reviewed": Search.reviewed.rawValue,
            ]
        )
        return PullRequestLists(
            viewer: first.viewer.login,
            mine: try await all(.mine, first.mine),
            requestedFromMe: try await all(.direct, first.direct),
            requested: try await all(.requested, first.requested),
            reviewed: try await all(.reviewed, first.reviewed)
        )
    }

    private func all(_ search: Search, _ first: SearchPage) async throws -> [PullRequest] {
        var page = first
        var nodes = first.nodes
        var count = 1
        while page.pageInfo.hasNextPage, let cursor = page.pageInfo.endCursor, count < Self.pageLimit {
            let next: NextPage = try await query(
                """
                query($text: String!, $after: String) {
                  search(query: $text, type: ISSUE, first: 50, after: $after) { ...Page }
                }
                \(Self.fragments)
                """,
                variables: ["text": search.rawValue, "after": cursor]
            )
            page = next.search
            nodes += page.nodes
            count += 1
        }
        return nodes.compactMap { $0?.pullRequest }
    }

    private static let fragments = """
        fragment Page on SearchResultItemConnection {
          pageInfo { hasNextPage endCursor }
          nodes { ...PR }
        }
        fragment PR on PullRequest {
          id number title url isDraft createdAt headRefName headRefOid
          mergeable mergeStateStatus reviewDecision
          repository { nameWithOwner }
          author { login avatarUrl(size: 48) }
          reviewThreads(first: 100) { nodes { isResolved } }
          latestOpinionatedReviews(first: 20) { nodes { state } }
          reviewRequests(first: 20) { nodes { requestedReviewer { ... on Team { combinedSlug } } } }
          viewerLatestReview { commit { oid } }
          commits(last: 1) { nodes { commit { statusCheckRollup { state } } } }
        }
        """
}

private struct FirstPage: Decodable, Sendable {
    struct Viewer: Decodable, Sendable { let login: String }
    let viewer: Viewer
    let mine: SearchPage
    let direct: SearchPage
    let requested: SearchPage
    let reviewed: SearchPage
}

private struct NextPage: Decodable, Sendable { let search: SearchPage }

private struct SearchPage: Decodable, Sendable {
    struct PageInfo: Decodable, Sendable {
        let hasNextPage: Bool
        let endCursor: String?
    }
    let pageInfo: PageInfo
    let nodes: [PullRequestNode?]
}

private struct Nodes<T: Decodable & Sendable>: Decodable, Sendable { let nodes: [T?]? }

private struct PullRequestNode: Decodable, Sendable {
    struct Repository: Decodable, Sendable { let nameWithOwner: String }
    struct Author: Decodable, Sendable { let login: String; let avatarUrl: URL? }
    struct Thread: Decodable, Sendable { let isResolved: Bool }
    struct Review: Decodable, Sendable { let state: String }
    struct Request: Decodable, Sendable {
        struct Reviewer: Decodable, Sendable { let combinedSlug: String? }
        let requestedReviewer: Reviewer?
    }
    struct ViewerReview: Decodable, Sendable {
        struct Commit: Decodable, Sendable { let oid: String }
        let commit: Commit?
    }
    struct CommitNode: Decodable, Sendable {
        struct Commit: Decodable, Sendable {
            struct Rollup: Decodable, Sendable { let state: String }
            let statusCheckRollup: Rollup?
        }
        let commit: Commit
    }

    let id: String
    let number: Int
    let title: String
    let url: URL
    let isDraft: Bool
    let createdAt: Date
    let headRefName: String
    let headRefOid: String
    let mergeable: String
    let mergeStateStatus: String
    let reviewDecision: String?
    let repository: Repository
    let author: Author?
    let reviewThreads: Nodes<Thread>?
    let latestOpinionatedReviews: Nodes<Review>?
    let reviewRequests: Nodes<Request>?
    let viewerLatestReview: ViewerReview?
    let commits: Nodes<CommitNode>?

    var pullRequest: PullRequest {
        PullRequest(
            id: id,
            number: number,
            title: title,
            url: url,
            repository: repository.nameWithOwner,
            author: author?.login ?? "ghost",
            avatarURL: author?.avatarUrl,
            branch: headRefName,
            headOid: headRefOid,
            isDraft: isDraft,
            createdAt: createdAt,
            ci: ci,
            mergeability: mergeability,
            review: review,
            unresolvedThreads: (reviewThreads?.nodes ?? []).filter { $0?.isResolved == false }.count,
            requestedTeams: (reviewRequests?.nodes ?? []).compactMap { $0?.requestedReviewer?.combinedSlug },
            updatedSinceMyReview: viewerLatestReview.map { $0.commit?.oid != headRefOid } ?? false
        )
    }

    private var ci: CIStatus {
        switch commits?.nodes?.first??.commit.statusCheckRollup?.state {
        case "SUCCESS": .passed
        case "FAILURE", "ERROR": .failed
        case "PENDING", "EXPECTED": .running
        default: .none
        }
    }

    private var mergeability: Mergeability {
        switch (mergeable, mergeStateStatus) {
        case ("CONFLICTING", _): .conflicting
        case ("MERGEABLE", "UNKNOWN"), ("UNKNOWN", _): .unknown
        case (_, "BLOCKED"): .blocked
        default: .clean
        }
    }

    private var review: ReviewState {
        switch reviewDecision {
        case "APPROVED": return .approved
        case "CHANGES_REQUESTED": return .changesRequested
        case "REVIEW_REQUIRED": return .pending
        default:
            // Without required reviews GitHub gives no decision, so the reviews decide.
            let states = (latestOpinionatedReviews?.nodes ?? []).compactMap { $0?.state }
            if states.contains("CHANGES_REQUESTED") { return .changesRequested }
            return states.contains("APPROVED") ? .approved : .pending
        }
    }
}
