import Foundation

extension GitHubClient {
    /// Repositories with a push after the given date, newest first.
    func recentRepositories(since: Date) async throws -> [String] {
        struct Repository: Decodable, Sendable {
            let full_name: String
            let pushed_at: Date?
            let archived: Bool
        }
        let repositories: [Repository] = try await get(
            "user/repos",
            query: [.init(name: "sort", value: "pushed"), .init(name: "per_page", value: "100")]
        )
        return repositories
            .filter { !$0.archived && ($0.pushed_at ?? .distantPast) > since }
            .map(\.full_name)
    }

    /// Teams of the user as `organization/slug`.
    func teams() async throws -> [String] {
        struct Team: Decodable, Sendable {
            struct Organization: Decodable, Sendable { let login: String }
            let slug: String
            let organization: Organization
        }
        let teams: [Team] = try await get("user/teams", query: [.init(name: "per_page", value: "100")])
        return teams.map { "\($0.organization.login)/\($0.slug)" }.sorted()
    }

    func runs(repository: String, actor: String) async throws -> [WorkflowRun] {
        let response: RunsResponse = try await get(
            "repos/\(repository)/actions/runs",
            query: [.init(name: "actor", value: actor), .init(name: "per_page", value: "50")]
        )
        return response.workflow_runs.map { $0.run(repository: repository) }
    }

    func progress(of run: WorkflowRun) async throws -> RunProgress {
        let response: JobsResponse = try await get(
            "repos/\(run.repository)/actions/runs/\(run.runID)/jobs",
            query: [.init(name: "per_page", value: "100")],
            cached: false
        )
        return RunProgress(
            currentJob: response.jobs.first { $0.status == "in_progress" }?.name,
            completedJobs: response.jobs.filter { $0.status == "completed" }.count,
            totalJobs: max(response.total_count, response.jobs.count)
        )
    }
}

private struct JobsResponse: Decodable, Sendable {
    struct Job: Decodable, Sendable { let name: String; let status: String }
    let total_count: Int
    let jobs: [Job]
}

private struct RunsResponse: Decodable, Sendable {
    struct Run: Decodable, Sendable {
        struct PullRequestLink: Decodable, Sendable { let number: Int }
        let id: Int
        let run_attempt: Int?
        let name: String?
        let display_title: String?
        let head_branch: String?
        let head_sha: String
        let event: String
        let status: String?
        let conclusion: String?
        let html_url: URL
        let created_at: Date
        let run_started_at: Date?
        let updated_at: Date
        let pull_requests: [PullRequestLink]?

        func run(repository: String) -> WorkflowRun {
            WorkflowRun(
                runID: id,
                attempt: run_attempt ?? 1,
                workflow: name ?? display_title ?? "Workflow",
                title: display_title ?? "",
                repository: repository,
                branch: head_branch ?? "",
                headSha: head_sha,
                trigger: RunTrigger(event: event),
                state: RunState(status: status, conclusion: conclusion),
                url: html_url,
                startedAt: run_started_at ?? created_at,
                updatedAt: updated_at,
                pullRequestNumber: pull_requests?.first?.number
            )
        }
    }
    let workflow_runs: [Run]
}
