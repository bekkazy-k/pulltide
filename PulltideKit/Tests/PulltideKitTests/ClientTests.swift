import Foundation
import Testing
@testable import PulltideKit

private let emptyPage = #"{"pageInfo":{"hasNextPage":false,"endCursor":null},"nodes":[]}"#

private func node(_ id: String, extra: String = "") -> String {
    """
    {"id":"\(id)","number":7,"title":"T","url":"https://github.com/acme/api/pull/7","isDraft":false,
    "createdAt":"2026-12-01T10:00:00Z","headRefName":"fix","headRefOid":"new","mergeable":"MERGEABLE",
    "mergeStateStatus":"CLEAN","reviewDecision":null,"repository":{"nameWithOwner":"acme/api"},
    "author":null,"reviewThreads":{"nodes":[{"isResolved":false},{"isResolved":true}]},
    "latestOpinionatedReviews":{"nodes":[{"state":"APPROVED"}]},
    "reviewRequests":{"nodes":[{"requestedReviewer":{"combinedSlug":"acme/web"}},{"requestedReviewer":{}},{"requestedReviewer":null}]},
    "viewerLatestReview":{"commit":{"oid":"old"}},
    "commits":{"nodes":[{"commit":{"statusCheckRollup":{"state":"ERROR"}}}]}\(extra)}
    """
}

private func lists(mine: String = emptyPage) -> String {
    """
    {"data":{"viewer":{"login":"me"},"mine":\(mine),"direct":\(emptyPage),"requested":\(emptyPage),"reviewed":\(emptyPage)}}
    """
}

private func runs(_ status: String, _ conclusion: String, id: Int = 1) -> String {
    """
    {"workflow_runs":[{"id":\(id),"run_attempt":1,"name":"Deploy","display_title":"T","head_branch":"main","head_sha":"s",
    "event":"workflow_dispatch","status":"\(status)","conclusion":\(conclusion),"html_url":"https://github.com/acme/api/actions/runs/1",
    "created_at":"2026-12-01T10:00:00Z","run_started_at":"2026-12-02T10:00:00Z","updated_at":"2026-12-02T10:05:00Z","pull_requests":[]}]}
    """
}

@Suite struct ClientTests {
    @Test func mapsPullRequestAndSkipsHiddenNodes() async throws {
        let page = #"{"pageInfo":{"hasNextPage":false,"endCursor":null},"nodes":[null,\#(node("a"))]}"#
        let transport = FakeTransport { _, _ in Reply(body: lists(mine: page)) }
        let result = try await client(transport).pullRequestLists()
        let item = try #require(result.mine.first)
        #expect(result.mine.count == 1 && result.viewer == "me")
        #expect(item.author == "ghost" && item.ci == .failed && item.review == .approved)
        #expect(item.unresolvedThreads == 1 && item.requestedTeams == ["acme/web"] && item.updatedSinceMyReview)
    }

    @Test func followsPages() async throws {
        let first = #"{"pageInfo":{"hasNextPage":true,"endCursor":"c1"},"nodes":[\#(node("a"))]}"#
        let second = #"{"data":{"search":{"pageInfo":{"hasNextPage":false,"endCursor":null},"nodes":[\#(node("b"))]}}}"#
        let transport = FakeTransport { _, count in Reply(body: count == 1 ? lists(mine: first) : second) }
        #expect(try await client(transport).pullRequestLists().mine.map(\.id) == ["a", "b"])
    }

    @Test func usesCachedBodyOn304() async throws {
        let transport = FakeTransport { request, count in
            if count == 1 { return Reply(body: runs("completed", #""success""#), headers: ["ETag": "\"v1\""]) }
            #expect(request.value(forHTTPHeaderField: "If-None-Match") == "\"v1\"")
            return Reply(status: 304, body: "")
        }
        let api = client(transport)
        let first = try await api.runs(repository: "acme/api", actor: "me")
        let second = try await api.runs(repository: "acme/api", actor: "me")
        #expect(first == second && second.first?.state == .succeeded && second.first?.trigger == .manual)
    }

    @Test func readsTokenAgainOnceAfter401() async throws {
        let recovering = FakeTransport { _, count in count == 1 ? Reply(status: 401) : Reply(body: "[]") }
        #expect(try await client(recovering).teams().isEmpty)
        let refusing = FakeTransport { _, _ in Reply(status: 401) }
        await #expect(throws: GitHubError.unauthorized) { try await client(refusing).teams() }
        #expect(await refusing.requests.count == 2)
    }

    @Test func reportsErrors() async {
        let none = FakeTransport { _, _ in Reply() }
        await #expect(throws: GitHubError.notSignedIn) { try await client(none, token: nil).teams() }
        #expect(await none.requests.isEmpty)
        let offline = FakeTransport { _, _ in throw URLError(.notConnectedToInternet) }
        await #expect(throws: GitHubError.offline) { try await client(offline).teams() }
        let limited = FakeTransport { _, _ in
            Reply(status: 403, headers: ["X-RateLimit-Remaining": "0", "X-RateLimit-Reset": "1800000100"])
        }
        await #expect(throws: GitHubError.rateLimited(until: now.addingTimeInterval(100))) { try await client(limited).teams() }
        let secondary = FakeTransport { _, _ in Reply(status: 403, headers: ["Retry-After": "30"]) }
        await #expect(throws: GitHubError.rateLimited(until: now.addingTimeInterval(30))) { try await client(secondary).teams() }
        let forbidden = FakeTransport { _, _ in Reply(status: 403, body: #"{"message":"SSO"}"#) }
        await #expect(throws: GitHubError.http(status: 403, message: "SSO")) { try await client(forbidden).teams() }
    }

    @Test func sendsOnlyReadRequestsToGitHub() async throws {
        let transport = FakeTransport { request, _ in Self.route(request, run: runs("in_progress", "null")) }
        _ = await SyncEngine(client: client(transport), now: { now }).refresh(previous: nil, settings: .init())
        for request in await transport.requests {
            #expect(request.url?.host() == "api.github.com")
            #expect(request.httpMethod == "GET" || request.url?.path() == "/graphql")
        }
    }

    static func route(_ request: URLRequest, run: String) -> Reply {
        let path = request.url!.path()
        if path == "/graphql" { return Reply(body: lists()) }
        if path == "/user/teams" { return Reply(status: 403) }
        if path == "/user/repos" {
            return Reply(body: """
                [{"full_name":"acme/api","pushed_at":"2027-01-14T10:00:00Z","archived":false},
                {"full_name":"acme/closed","pushed_at":"2027-01-14T10:00:00Z","archived":false},
                {"full_name":"acme/old","pushed_at":"2020-01-01T10:00:00Z","archived":false}]
                """)
        }
        if path.hasSuffix("/jobs") {
            return Reply(body: """
                {"total_count":3,"jobs":[{"name":"Lint","status":"completed"},{"name":"Run tests","status":"in_progress"},{"name":"Deploy","status":"queued"}]}
                """)
        }
        if path.contains("acme/closed") { return Reply(status: 404) }
        return Reply(body: run)
    }
}

@Suite struct EngineTests {
    @Test func loadsRunsProgressAndSkipsClosedRepository() async throws {
        let transport = FakeTransport { request, _ in ClientTests.route(request, run: runs("in_progress", "null")) }
        let outcome = await SyncEngine(client: client(transport), now: { now }).refresh(previous: nil, settings: .init())
        let loaded = try #require(outcome.snapshot)
        #expect(outcome.error == nil && outcome.skippedRepositories == ["acme/closed"])
        #expect(loaded.repositories == ["acme/api", "acme/closed"])
        #expect(loaded.runs.first?.progress == RunProgress(currentJob: "Run tests", completedJobs: 1, totalJobs: 3))
    }

    @Test func failureKeepsPreviousData() async {
        let old = snapshot(mine: [pr("1")], runs: [run(1)])
        let offline = FakeTransport { _, _ in throw URLError(.timedOut) }
        let outcome = await SyncEngine(client: client(offline)).refresh(previous: old, settings: .init())
        #expect(outcome.snapshot == old && outcome.error == .offline)

        let noActions = FakeTransport { request, _ in
            request.url!.path() == "/graphql" ? Reply(body: lists()) : Reply(status: 500)
        }
        let partial = await SyncEngine(client: client(noActions)).refresh(previous: old, settings: .init())
        #expect(partial.snapshot?.mine.isEmpty == true && partial.snapshot?.runs == old.runs)
        #expect(partial.snapshot?.fetchedAt == old.fetchedAt && partial.error != nil)
    }

    @Test func otherAccountDoesNotInheritData() async {
        let transport = FakeTransport { request, _ in ClientTests.route(request, run: #"{"workflow_runs":[]}"#) }
        let old = snapshot(runs: [run(1, repository: "acme/closed")], teams: ["x/y"], viewer: "other")
        let outcome = await SyncEngine(client: client(transport), now: { now }).refresh(previous: old, settings: .init())
        #expect(outcome.snapshot?.viewer == "me" && outcome.snapshot?.runs.isEmpty == true)
        #expect(outcome.snapshot?.teams.isEmpty == true)
    }

    @Test func activeRefreshTouchesOnlyActiveRepositories() async {
        let transport = FakeTransport { request, _ in ClientTests.route(request, run: runs("completed", #""failure""#)) }
        let old = snapshot(runs: [run(1, repository: "acme/api", state: .active), run(9)])
        let outcome = await SyncEngine(client: client(transport)).refreshActiveRuns(previous: old)
        #expect(await transport.requests.count == 1)
        #expect(outcome.snapshot?.runs.map(\.state) == [.succeeded, .failed])
    }
}

@Suite struct GhTokenTests {
    @Test func missingCommandFailureAndTimeout() async {
        #expect(await GhTokenSource.run("/no/such/file", []) == nil)
        #expect(await GhTokenSource.run("/usr/bin/false", []) == nil)
        #expect(await GhTokenSource.run("/bin/echo", ["abc"]) == "abc\n")
        #expect(await GhTokenSource.run("/bin/sleep", ["5"], timeout: 0.2) == nil)
    }
}
