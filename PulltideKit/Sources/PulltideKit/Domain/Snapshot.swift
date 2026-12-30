import Foundation

/// Everything the app knows about GitHub at one moment, before user filters.
public struct Snapshot: Codable, Equatable, Sendable {
    public var viewer: String
    /// Time of the last fully successful update.
    public var fetchedAt: Date
    public var mine: [PullRequest]
    public var requestedFromMe: [PullRequest]
    /// Personal and team requests together.
    public var requested: [PullRequest]
    public var reviewed: [PullRequest]
    public var runs: [WorkflowRun]
    public var teams: [String]
    public var repositories: [String]

    public init(
        viewer: String, fetchedAt: Date, mine: [PullRequest] = [], requestedFromMe: [PullRequest] = [],
        requested: [PullRequest] = [], reviewed: [PullRequest] = [], runs: [WorkflowRun] = [],
        teams: [String] = [], repositories: [String] = []
    ) {
        self.viewer = viewer
        self.fetchedAt = fetchedAt
        self.mine = mine
        self.requestedFromMe = requestedFromMe
        self.requested = requested
        self.reviewed = reviewed
        self.runs = runs
        self.teams = teams
        self.repositories = repositories
    }
}
