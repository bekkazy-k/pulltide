import Foundation

public enum CIStatus: String, Codable, Sendable { case passed, failed, running, none }
public enum ReviewState: String, Codable, Sendable { case pending, approved, changesRequested }

public enum Mergeability: String, Codable, Sendable {
    case clean, conflicting
    /// Branch rules do not allow the merge yet.
    case blocked
    /// GitHub has not calculated the value yet.
    case unknown
}

public struct PullRequest: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var number: Int
    public var title: String
    public var url: URL
    /// `owner/name`
    public var repository: String
    public var author: String
    public var avatarURL: URL?
    public var branch: String
    public var headOid: String
    public var isDraft: Bool
    public var createdAt: Date
    public var ci: CIStatus
    public var mergeability: Mergeability
    public var review: ReviewState
    public var unresolvedThreads: Int
    /// Teams with a pending review request, as `organization/slug`.
    public var requestedTeams: [String]
    public var updatedSinceMyReview: Bool

    public init(
        id: String, number: Int, title: String, url: URL, repository: String, author: String,
        avatarURL: URL? = nil, branch: String, headOid: String, isDraft: Bool = false, createdAt: Date,
        ci: CIStatus = .none, mergeability: Mergeability = .clean, review: ReviewState = .pending,
        unresolvedThreads: Int = 0, requestedTeams: [String] = [], updatedSinceMyReview: Bool = false
    ) {
        self.id = id
        self.number = number
        self.title = title
        self.url = url
        self.repository = repository
        self.author = author
        self.avatarURL = avatarURL
        self.branch = branch
        self.headOid = headOid
        self.isDraft = isDraft
        self.createdAt = createdAt
        self.ci = ci
        self.mergeability = mergeability
        self.review = review
        self.unresolvedThreads = unresolvedThreads
        self.requestedTeams = requestedTeams
        self.updatedSinceMyReview = updatedSinceMyReview
    }

    public var repositoryName: String { repository.split(separator: "/").last.map(String.init) ?? repository }

    /// Identifies a CI failure of one commit.
    var failureKey: String { "ci:\(id):\(headOid)" }

    /// Keeps the last known merge state while GitHub calculates the new one.
    func keepingMergeability(from previous: PullRequest?) -> PullRequest {
        guard mergeability == .unknown, let previous, previous.headOid == headOid else { return self }
        var copy = self
        copy.mergeability = previous.mergeability
        return copy
    }
}
