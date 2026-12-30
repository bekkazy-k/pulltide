import Foundation
import PulltideKit

/// Invented data for screenshots and UI work.
enum DemoData {
    static func snapshot(now: Date) -> Snapshot {
        func pullRequest(
            _ number: Int, _ title: String, _ repository: String, author: String = "me", days: Double,
            branch: String, draft: Bool = false, ci: CIStatus = .passed, merge: Mergeability = .clean,
            review: ReviewState = .pending, threads: Int = 0, updated: Bool = false
        ) -> PullRequest {
            PullRequest(
                id: "demo-\(number)", number: number, title: title,
                url: URL(string: "https://github.com/acme/\(repository)/pull/\(number)")!,
                repository: "acme/\(repository)", author: author, branch: branch, headOid: "\(number)",
                isDraft: draft, createdAt: now.addingTimeInterval(-days * 86400), ci: ci, mergeability: merge,
                review: review, unresolvedThreads: threads, updatedSinceMyReview: updated
            )
        }
        func run(
            _ id: Int, _ workflow: String, branch: String = "main", trigger: RunTrigger = .push, _ state: RunState,
            started: TimeInterval, lasted: TimeInterval, pullRequest: Int? = nil, progress: RunProgress? = nil
        ) -> WorkflowRun {
            let start = now.addingTimeInterval(-started)
            return WorkflowRun(
                runID: id, workflow: workflow, repository: "acme/web-app", branch: branch, trigger: trigger,
                state: state, url: URL(string: "https://github.com/acme/web-app/actions/runs/\(id)")!,
                startedAt: start, updatedAt: start.addingTimeInterval(lasted), pullRequestNumber: pullRequest,
                progress: progress
            )
        }
        let direct = [
            pullRequest(415, "Add analytics events", "frontend", author: "anna", days: 1, branch: "analytics", review: .approved, threads: 2),
            pullRequest(408, "Improve mobile layout for the checkout and cart pages", "web-app", author: "mike", days: 5, branch: "mobile", ci: .failed, merge: .conflicting, review: .changesRequested, threads: 3),
        ]
        return Snapshot(
            viewer: "me",
            fetchedAt: now.addingTimeInterval(-20),
            mine: [
                pullRequest(412, "Fix rounding in totals", "web-app", days: 2, branch: "fix/rounding", ci: .failed, merge: .conflicting, threads: 3),
                pullRequest(389, "Add import retry", "web-app", days: 3, branch: "feature/import-retry", review: .changesRequested),
                pullRequest(401, "Update webhook schema", "api", days: 4, branch: "webhook-schema", review: .approved),
                pullRequest(376, "Refactor queue worker", "worker", days: 5, branch: "queue-refactor", ci: .running, threads: 1),
                pullRequest(372, "New settings page", "web-app", days: 6, branch: "settings", draft: true, ci: .none),
            ],
            requestedFromMe: direct,
            requested: direct + [
                pullRequest(407, "Fix API response format", "api", author: "kate", days: 2, branch: "format", ci: .none, threads: 1),
            ],
            reviewed: [
                pullRequest(403, "Update dependencies", "backend", author: "alex", days: 3, branch: "deps", threads: 1, updated: true),
            ],
            runs: [
                run(1, "Deploy staging", branch: "fix/rounding", trigger: .manual, .active, started: 134, lasted: 0, pullRequest: 412,
                    progress: RunProgress(currentJob: "Run tests", completedJobs: 3, totalJobs: 5)),
                run(2, "Build and test", .succeeded, started: 7452, lasted: 252),
                run(3, "Deploy production", trigger: .manual, .failed, started: 18381, lasted: 381),
                run(4, "Lint and format", branch: "feature/import-retry", trigger: .pullRequest, .cancelled, started: 25240, lasted: 40, pullRequest: 389),
            ],
            teams: ["acme/backend", "acme/frontend", "acme/mobile", "acme/platform"],
            repositories: ["acme/web-app", "acme/api", "acme/frontend", "acme/backend", "acme/worker"]
        )
    }
}
