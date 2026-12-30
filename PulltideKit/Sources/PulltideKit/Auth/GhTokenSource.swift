import Foundation

/// Reads the token of the signed-in GitHub CLI.
public struct GhTokenSource: TokenSource {
    public let origin = TokenOrigin.gitHubCLI
    private let customPath: @Sendable () -> String?

    public init(customPath: @escaping @Sendable () -> String? = { nil }) {
        self.customPath = customPath
    }

    public static let defaultPaths = [
        "/opt/homebrew/bin/gh",
        "/usr/local/bin/gh",
        "/opt/local/bin/gh",
        "/run/current-system/sw/bin/gh",
    ]

    /// Apps started from Finder do not get the shell PATH, so known locations are checked.
    public func executablePath() -> String? {
        let custom = customPath().map { ($0 as NSString).expandingTildeInPath }
        return ([custom].compactMap { $0 } + Self.defaultPaths)
            .first { !$0.isEmpty && FileManager.default.isExecutableFile(atPath: $0) }
    }

    public func token() async -> String? {
        guard let path = executablePath() else { return nil }
        let output = await Self.run(path, ["auth", "token", "--hostname", "github.com"])
        let token = output?.trimmingCharacters(in: .whitespacesAndNewlines)
        return token?.isEmpty == false ? token : nil
    }

    static func run(_ path: String, _ arguments: [String], timeout: TimeInterval = 10) async -> String? {
        await withCheckedContinuation { continuation in
            let process = Process()
            let output = Pipe()
            process.executableURL = URL(fileURLWithPath: path)
            process.arguments = arguments
            process.standardOutput = output
            process.standardError = FileHandle.nullDevice
            process.standardInput = FileHandle.nullDevice
            // The output is one short line, so it always fits the pipe buffer.
            process.terminationHandler = { finished in
                let data = output.fileHandleForReading.readDataToEndOfFile()
                let succeeded = finished.terminationReason == .exit && finished.terminationStatus == 0
                continuation.resume(returning: succeeded ? String(decoding: data, as: UTF8.self) : nil)
            }
            do {
                try process.run()
            } catch {
                process.terminationHandler = nil
                continuation.resume(returning: nil)
                return
            }
            let pid = process.processIdentifier
            let box = ProcessBox(process)
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout) {
                if box.process.isRunning, box.process.processIdentifier == pid { box.process.terminate() }
            }
        }
    }
}

/// `Process` is not Sendable. Only `isRunning` and `terminate` are used across threads.
private final class ProcessBox: @unchecked Sendable {
    let process: Process
    init(_ process: Process) { self.process = process }
}
