import Foundation

public enum NotificationKind: String, Codable, CaseIterable, Sendable {
    case reviewRequested, ciFailed, approved, changesRequested, manualRunFinished
}

public struct AppSettings: Codable, Equatable, Sendable {
    public var refreshInterval = 60
    public var countToReview = true
    public var countNeedsAction = true
    public var countReadyToMerge = false

    public var showRequestedFromMe = true
    public var showRequestedFromTeam = true
    public var showUpdatedSinceReview = true
    public var hiddenTeams: Set<String> = []
    public var highlightAfterDays = 3

    public var showMyDrafts = true

    public var runTriggers = Set(RunTrigger.allCases)
    public var runPeriodHours = 24
    public var pinnedRepositories: [String] = []
    public var excludedRepositories: [String] = []

    public var mutedNotifications: Set<NotificationKind> = []

    public var ghPath = ""

    public init() {}

    /// Missing keys keep defaults, so old settings survive an app update.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, _ target: inout T) {
            if let value = try? values.decode(T.self, forKey: key) { target = value }
        }
        read(.refreshInterval, &refreshInterval)
        read(.countToReview, &countToReview)
        read(.countNeedsAction, &countNeedsAction)
        read(.countReadyToMerge, &countReadyToMerge)
        read(.showRequestedFromMe, &showRequestedFromMe)
        read(.showRequestedFromTeam, &showRequestedFromTeam)
        read(.showUpdatedSinceReview, &showUpdatedSinceReview)
        read(.hiddenTeams, &hiddenTeams)
        read(.highlightAfterDays, &highlightAfterDays)
        read(.showMyDrafts, &showMyDrafts)
        read(.runTriggers, &runTriggers)
        read(.runPeriodHours, &runPeriodHours)
        read(.pinnedRepositories, &pinnedRepositories)
        read(.excludedRepositories, &excludedRepositories)
        read(.mutedNotifications, &mutedNotifications)
        read(.ghPath, &ghPath)
    }

    public static func load(from defaults: UserDefaults, key: String = "settings") -> AppSettings {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(AppSettings.self, from: $0) } ?? AppSettings()
    }

    public func save(to defaults: UserDefaults, key: String = "settings") {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: key) }
    }

    /// Recent repositories (up to 20) and pinned ones, without excluded ones.
    public func repositoriesToWatch(recent: [String]) -> [String] {
        let excluded = Set(excludedRepositories)
        var used = Set<String>()
        let automatic = recent.filter { !excluded.contains($0) }.prefix(20)
        return (pinnedRepositories + automatic).filter { !excluded.contains($0) && used.insert($0).inserted }
    }

    /// Accepts `owner/name` or a GitHub link.
    public static func repositoryName(from text: String) -> String? {
        var value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["https://github.com/", "http://github.com/", "github.com/"] where value.hasPrefix(prefix) {
            value.removeFirst(prefix.count)
        }
        let parts = value.split(separator: "/", omittingEmptySubsequences: true)
        let allowed = CharacterSet.alphanumerics.union(.init(charactersIn: "-_."))
        guard parts.count >= 2, parts.prefix(2).allSatisfy({
            $0.unicodeScalars.allSatisfy(allowed.contains) && $0 != "." && $0 != ".."
        }) else { return nil }
        return "\(parts[0])/\(parts[1])"
    }
}
