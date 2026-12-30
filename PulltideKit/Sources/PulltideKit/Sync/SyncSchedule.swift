import Foundation

/// Decides which update is due. The app asks a few times per minute.
public struct SyncSchedule: Sendable {
    public enum Action: Sendable, Equatable { case none, activeRuns, full }

    public static let activeInterval: TimeInterval = 15

    public var lastFull: Date?
    public var lastActive: Date?
    public var lastError: GitHubError?

    public init() {}

    public func action(now: Date, interval: TimeInterval, hasActiveRuns: Bool) -> Action {
        if case .rateLimited(let until) = lastError, now < until { return .none }
        guard let lastFull else { return .full }
        // The network often returns a few seconds after wake, so an offline retry comes sooner.
        let fullInterval = lastError == .offline ? min(interval, Self.activeInterval) : interval
        if now.timeIntervalSince(lastFull) >= fullInterval { return .full }
        let latest = max(lastFull, lastActive ?? .distantPast)
        if hasActiveRuns, now.timeIntervalSince(latest) >= Self.activeInterval { return .activeRuns }
        return .none
    }
}
