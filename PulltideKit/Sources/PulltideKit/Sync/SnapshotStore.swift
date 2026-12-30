import Foundation

public struct StoredState: Codable, Equatable, Sendable {
    public var snapshot: Snapshot?
    public var seenFailures: Set<String>

    public init(snapshot: Snapshot? = nil, seenFailures: Set<String> = []) {
        self.snapshot = snapshot
        self.seenFailures = seenFailures
    }
}

public struct SnapshotStore: Sendable {
    private let file: URL

    public init(directory: URL) {
        file = directory.appending(path: "state.json")
    }

    /// A damaged or old file is the same as no file: the next update creates it again.
    public func load() -> StoredState {
        guard let data = try? Data(contentsOf: file),
              let state = try? JSONDecoder().decode(StoredState.self, from: data) else { return StoredState() }
        return state
    }

    public func save(_ state: StoredState) throws {
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try JSONEncoder().encode(state).write(to: file, options: .atomic)
    }
}
