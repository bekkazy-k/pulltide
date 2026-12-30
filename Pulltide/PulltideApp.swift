import AppKit

@main
enum PulltideApp {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var model: AppModel?
    private var statusItem: StatusItemController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = Self.makeMenu()
        let options = LaunchOptions(arguments: CommandLine.arguments)
        if let name = options.appearance { NSApp.appearance = NSAppearance(named: name) }

        let model = AppModel(isDemo: options.isDemo)
        if let tab = options.tab { model.tab = tab }
        self.model = model
        let settingsWindow = SettingsWindowController(model: model)
        let statusItem = StatusItemController(model: model, openSettings: settingsWindow.show)
        self.statusItem = statusItem
        model.start()

        if options.opensPopover {
            // The status bar needs a moment to place the new item.
            Task {
                try? await Task.sleep(for: .seconds(1))
                statusItem.showPopover(staysOpen: options.snapshotDirectory != nil)
            }
        }
        if let section = options.settingsSection { settingsWindow.show(section) }
        #if DEBUG
        if let directory = options.snapshotDirectory {
            Task {
                try? await Task.sleep(for: .seconds(3))
                DebugSnapshot.save(to: directory, name: options.snapshotName)
                NSApp.terminate(nil)
            }
        }
        #endif
    }

    /// The app shows no menu, but text fields need these items for copy and paste shortcuts.
    private static func makeMenu() -> NSMenu {
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let window = NSMenu(title: "Window")
        window.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        window.addItem(withTitle: "Quit Pulltide", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        let menu = NSMenu()
        for submenu in [window, edit] {
            let item = NSMenuItem()
            item.submenu = submenu
            menu.addItem(item)
        }
        return menu
    }
}
