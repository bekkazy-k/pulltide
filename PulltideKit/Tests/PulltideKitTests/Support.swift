import Foundation
@testable import PulltideKit

let now = Date(timeIntervalSince1970: 1_800_000_000)

func pr(
    _ id: String, author: String = "me", repository: String = "acme/web-app", number: Int = 1,
    branch: String = "feature", head: String = "h1", draft: Bool = false, age: TimeInterval = 3600,
    ci: CIStatus = .passed, merge: Mergeability = .clean, review: ReviewState = .pending,
    teams: [String] = [], updated: Bool = false
) -> PullRequest {
    PullRequest(
        id: id, number: number, title: "PR \(id)", url: URL(string: "https://github.com/\(repository)/pull/\(number)")!,
        repository: repository, author: author, branch: branch, headOid: head, isDraft: draft,
        createdAt: now.addingTimeInterval(-age), ci: ci, mergeability: merge, review: review,
        requestedTeams: teams, updatedSinceMyReview: updated
    )
}

func run(
    _ id: Int, attempt: Int = 1, repository: String = "acme/web-app", branch: String = "main", sha: String = "s",
    trigger: RunTrigger = .push, state: RunState = .succeeded, started: TimeInterval = 600,
    updated: TimeInterval = 300, pr: Int? = nil
) -> WorkflowRun {
    WorkflowRun(
        runID: id, attempt: attempt, workflow: "Build", repository: repository, branch: branch, headSha: sha,
        trigger: trigger, state: state, url: URL(string: "https://github.com/\(repository)/actions/runs/\(id)")!,
        startedAt: now.addingTimeInterval(-started), updatedAt: now.addingTimeInterval(-updated), pullRequestNumber: pr
    )
}

func snapshot(
    mine: [PullRequest] = [], direct: [PullRequest] = [], requested: [PullRequest] = [],
    reviewed: [PullRequest] = [], runs: [WorkflowRun] = [], teams: [String] = [], viewer: String = "me"
) -> Snapshot {
    Snapshot(
        viewer: viewer, fetchedAt: now.addingTimeInterval(-400), mine: mine, requestedFromMe: direct,
        requested: requested, reviewed: reviewed, runs: runs, teams: teams
    )
}

struct FixedToken: TokenSource {
    let origin = TokenOrigin.gitHubCLI
    let value: String?
    func token() async -> String? { value }
}

struct Reply: Sendable {
    var status = 200
    var body = "{}"
    var headers: [String: String] = [:]
}

actor FakeTransport: HTTPTransport {
    private let handler: @Sendable (URLRequest, Int) throws -> Reply
    private(set) var requests: [URLRequest] = []

    init(_ handler: @escaping @Sendable (URLRequest, Int) throws -> Reply) { self.handler = handler }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        requests.append(request)
        let reply = try handler(request, requests.count)
        let response = HTTPURLResponse(
            url: request.url!, statusCode: reply.status, httpVersion: nil, headerFields: reply.headers
        )!
        return (Data(reply.body.utf8), response)
    }
}

func client(_ transport: FakeTransport, token: String? = "test") -> GitHubClient {
    GitHubClient(tokens: TokenProvider(sources: [FixedToken(value: token)]), transport: transport, now: { now })
}
