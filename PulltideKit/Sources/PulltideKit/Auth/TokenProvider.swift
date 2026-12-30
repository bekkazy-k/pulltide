import Foundation

public enum TokenOrigin: String, Sendable {
    case gitHubCLI
    case keychain
}

public protocol TokenSource: Sendable {
    var origin: TokenOrigin { get }
    /// Returns nil when this source has no token.
    func token() async -> String?
}

public struct AccessToken: Sendable, Equatable {
    public let value: String
    public let origin: TokenOrigin
}

/// Asks each source in order and keeps the result in memory only.
public actor TokenProvider {
    private let sources: [any TokenSource]
    private var cached: AccessToken?

    public init(sources: [any TokenSource]) {
        self.sources = sources
    }

    public func current() async -> AccessToken? {
        if let cached { return cached }
        for source in sources {
            if let value = await source.token(), !value.isEmpty {
                let token = AccessToken(value: value, origin: source.origin)
                cached = token
                return token
            }
        }
        return nil
    }

    /// Forgets the token, so the next request reads it from the source again.
    public func invalidate() {
        cached = nil
    }
}
