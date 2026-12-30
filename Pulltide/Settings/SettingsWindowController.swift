import AppKit
import Observation
import SwiftUI

@Observable
final class SettingsNavigation {
    var section: SettingsSection = .general
}

final class SettingsWindowController {
    private let model: AppModel
    private let navigation = SettingsNavigation()
    private var window: NSWindow?

    init(model: AppModel) {
        self.model = model
    }

    func show() {
        let window = window ?? makeWindow()
        self.window = window
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    func show(_ section: SettingsSection) {
        navigation.section = section
        show()
    }

    private func makeWindow() -> NSWindow {
        let window = NSWindow(contentViewController: NSHostingController(
            rootView: SettingsView(model: model, navigation: navigation)
        ))
        window.title = String(localized: "Pulltide Settings")
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.setContentSize(NSSize(width: 680, height: 480))
        window.isReleasedWhenClosed = false
        window.center()
        return window
    }
}
