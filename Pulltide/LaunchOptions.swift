import AppKit
import PulltideKit

/// `--demo` shows invented data without network. The other options help to make screenshots.
struct LaunchOptions {
    var isDemo = false
    var appearance: NSAppearance.Name?
    var opensPopover = false
    var tab: DashboardTab?
    var settingsSection: SettingsSection?
    var snapshotDirectory: String?
    var snapshotName = "demo"

    init(arguments: [String]) {
        isDemo = arguments.contains("--demo")
        guard isDemo else { return }
        if arguments.contains("--dark") { appearance = .darkAqua }
        if arguments.contains("--light") { appearance = .aqua }
        opensPopover = arguments.contains("--open")
        func value(after name: String) -> String? {
            arguments.firstIndex(of: name).flatMap { arguments.indices.contains($0 + 1) ? arguments[$0 + 1] : nil }
        }
        tab = value(after: "--tab").flatMap(DashboardTab.init(rawValue:))
        snapshotDirectory = value(after: "--snapshot")
        snapshotName = value(after: "--name") ?? snapshotName
        settingsSection = value(after: "--settings").flatMap(SettingsSection.init(rawValue:))
    }
}
