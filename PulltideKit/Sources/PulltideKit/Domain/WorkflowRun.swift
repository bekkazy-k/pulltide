import Foundation

public enum RunTrigger: String, Codable, CaseIterable, Sendable {
    case manual, pullRequest, push, other

    init(event: String) {
        self = switch event {
        case "workflow_dispatch": .manual
        case "pull_request", "pull_request_target", "pull_request_review": .pullRequest
        case "push": .push
        default: .other
        }
    }
}

public enum RunState: String, Codable, Sendable {
    case active, succeeded, failed, cancelled, neutral

    init(status: String?, conclusion: String?) {
        guard status == "completed" else {
            self = .active
            return
        }
        self = switch conclusion {
        case "success": .succeeded
        case "failure", "timed_out", "startup_failure": .failed
        case "cancelled": .cancelled
        default: .neutral
        }
    }
}

public struct RunProgress: Codable, Hashable, Sendable {
    public var currentJob: String?
    public var completedJobs: Int
    public var totalJobs: Int

    public init(currentJob: String?, completedJobs: Int, totalJobs: Int) {
        self.currentJob = currentJob
        self.completedJobs = completedJobs
        self.totalJobs = totalJobs
    }
}

public struct WorkflowRun: Codable, Identifiable, Hashable, Sendable {
    public var runID: Int
    public var attempt: Int
    public var workflow: String
    public var title: String
    public var repository: String
    public var branch: String
    public var headSha: String
    public var trigger: RunTrigger
    public var state: RunState
    public var url: URL
    public var startedAt: Date
    public var updatedAt: Date
    public var pullRequestNumber: Int?
    public var progress: RunProgress?

    public init(
        runID: Int, attempt: Int = 1, workflow: String, title: String = "", repository: String,
        branch: String, headSha: String = "", trigger: RunTrigger, state: RunState, url: URL,
        startedAt: Date, updatedAt: Date, pullRequestNumber: Int? = nil, progress: RunProgress? = nil
    ) {
        self.runID = runID
        self.attempt = attempt
        self.workflow = workflow
        self.title = title
        self.repository = repository
        self.branch = branch
        self.headSha = headSha
        self.trigger = trigger
        self.state = state
        self.url = url
        self.startedAt = startedAt
        self.updatedAt = updatedAt
        self.pullRequestNumber = pullRequestNumber
        self.progress = progress
    }

    /// Each attempt is a separate event, so a failed retry is reported again.
    public var id: String { "run:\(runID):\(attempt)" }
    public var repositoryName: String { repository.split(separator: "/").last.map(String.init) ?? repository }
    public var duration: TimeInterval { max(0, updatedAt.timeIntervalSince(startedAt)) }

    /// Adds the PR number and title when one of the user's PRs has the same commit or branch.
    func linked(to pullRequests: [PullRequest]) -> WorkflowRun {
        let sameRepository = pullRequests.filter { $0.repository == repository }
        let match = sameRepository.first { $0.number == pullRequestNumber }
            ?? sameRepository.first { $0.headOid == headSha }
            ?? (trigger == .pullRequest ? sameRepository.first { $0.branch == branch } : nil)
        guard let match else { return self }
        var copy = self
        copy.pullRequestNumber = match.number
        copy.title = match.title
        return copy
    }
}
