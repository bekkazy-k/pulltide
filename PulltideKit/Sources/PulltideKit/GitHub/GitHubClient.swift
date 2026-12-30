import Foundation

public enum GitHubError: Error, Equatable, Sendable {
    case notSignedIn
    case unauthorized
    case rateLimited(until: Date)
    case offline
    case http(status: Int, message: String?)
    case invalidResponse(String)
}

public protocol HTTPTransport: Sendable {
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

public struct URLSessionTransport: HTTPTransport {
    private let session: URLSession

    public init() {
        let configuration = URLSessionConfiguration.ephemeral
        // GitHubClient handles ETag itself, so the system cache must not hide 304 answers.
        configuration.urlCache = nil
        configuration.timeoutIntervalForRequest = 20
        session = URLSession(configuration: configuration)
    }

    public func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw GitHubError.invalidResponse("Not an HTTP response")
        }
        return (data, http)
    }
}

/// Read-only GitHub client. It can send only REST `GET` requests and GraphQL queries.
public actor GitHubClient {
    private static let host = URL(string: "https://api.github.com")!

    private let tokens: TokenProvider
    private let transport: any HTTPTransport
    private let now: @Sendable () -> Date
    private var cache: [URL: (etag: String, data: Data)] = [:]

    public init(
        tokens: TokenProvider,
        transport: any HTTPTransport = URLSessionTransport(),
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.tokens = tokens
        self.transport = transport
        self.now = now
    }

    func get<T: Decodable & Sendable>(
        _ path: String,
        query: [URLQueryItem] = [],
        cached: Bool = true
    ) async throws -> T {
        var components = URLComponents(
            url: Self.host.appending(path: path), resolvingAgainstBaseURL: false
        )!
        if !query.isEmpty { components.queryItems = query }
        let url = components.url!
        var request = URLRequest(url: url)
        let known = cached ? cache[url] : nil
        if let known { request.setValue(known.etag, forHTTPHeaderField: "If-None-Match") }

        let (data, response) = try await send(request)
        if response.statusCode == 304, let known { return try Self.decode(known.data) }
        try check(data, response)
        let value: T = try Self.decode(data)
        if cached, let etag = response.value(forHTTPHeaderField: "ETag") { cache[url] = (etag, data) }
        return value
    }

    func query<T: Decodable & Sendable>(_ text: String, variables: [String: String?]) async throws -> T {
        precondition(text.hasPrefix("query"), "Only GraphQL queries are allowed")
        var request = URLRequest(url: Self.host.appending(path: "graphql"))
        request.httpMethod = "POST"
        request.httpBody = try JSONEncoder().encode(GraphQLRequest(query: text, variables: variables))

        let (data, response) = try await send(request)
        try check(data, response)
        let body: GraphQLResponse<T> = try Self.decode(data)
        if body.errors?.contains(where: { $0.type == "RATE_LIMITED" }) == true {
            throw GitHubError.rateLimited(until: resetDate(response))
        }
        // Partial data is normal: an organization can hide its nodes behind SSO.
        guard let value = body.data else {
            throw GitHubError.invalidResponse(body.errors?.first?.message ?? "Empty GraphQL response")
        }
        return value
    }

    private func send(_ original: URLRequest) async throws -> (Data, HTTPURLResponse) {
        for attempt in 0..<2 {
            guard let token = await tokens.current() else { throw GitHubError.notSignedIn }
            var request = original
            request.setValue("Bearer \(token.value)", forHTTPHeaderField: "Authorization")
            request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
            request.setValue("Pulltide", forHTTPHeaderField: "User-Agent")
            let result: (Data, HTTPURLResponse)
            do {
                result = try await transport.send(request)
            } catch is URLError {
                throw GitHubError.offline
            }
            guard result.1.statusCode == 401 else { return result }
            // The CLI token can change while the app runs. Read it again once.
            await tokens.invalidate()
            if attempt == 1 { break }
        }
        throw GitHubError.unauthorized
    }

    private func check(_ data: Data, _ response: HTTPURLResponse) throws {
        let status = response.statusCode
        guard !(200..<300).contains(status) else { return }
        if status == 403 || status == 429 {
            if let seconds = response.value(forHTTPHeaderField: "Retry-After").flatMap(TimeInterval.init) {
                throw GitHubError.rateLimited(until: now().addingTimeInterval(seconds))
            }
            if status == 429 || response.value(forHTTPHeaderField: "X-RateLimit-Remaining") == "0" {
                throw GitHubError.rateLimited(until: resetDate(response))
            }
        }
        let message = try? JSONDecoder().decode(ErrorBody.self, from: data).message
        throw GitHubError.http(status: status, message: message)
    }

    private func resetDate(_ response: HTTPURLResponse) -> Date {
        response.value(forHTTPHeaderField: "X-RateLimit-Reset")
            .flatMap(TimeInterval.init)
            .map(Date.init(timeIntervalSince1970:)) ?? now().addingTimeInterval(60)
    }

    private static func decode<T: Decodable>(_ data: Data) throws -> T {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            throw GitHubError.invalidResponse(String(describing: error))
        }
    }
}

private struct ErrorBody: Decodable { let message: String }

private struct GraphQLRequest: Encodable {
    let query: String
    let variables: [String: String?]
}

private struct GraphQLResponse<T: Decodable>: Decodable {
    struct Failure: Decodable {
        let type: String?
        let message: String
    }
    let data: T?
    let errors: [Failure]?
}
