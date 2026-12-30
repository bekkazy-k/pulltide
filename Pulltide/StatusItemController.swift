import AppKit
import PulltideKit
import SwiftUI

final class StatusItemController: NSObject, NSPopoverDelegate {
    private let model: AppModel
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popover = NSPopover()
    private let dot = DotView()

    init(model: AppModel, openSettings: @escaping () -> Void) {
        self.model = model
        super.init()

        let view = PopoverView(
            model: model,
            open: { [weak self] url in
                NSWorkspace.shared.open(url)
                self?.popover.performClose(nil)
            },
            openSettings: { [weak self] in
                self?.popover.performClose(nil)
                openSettings()
            }
        )
        popover.contentViewController = NSHostingController(rootView: view)
        popover.contentSize = PopoverView.size
        popover.behavior = .transient
        popover.delegate = self

        if let button = item.button {
            button.image = Self.icon
            button.imagePosition = .imageLeading
            button.target = self
            button.action = #selector(togglePopover)
            dot.frame = NSRect(x: 0, y: 0, width: 7, height: 7)
            button.addSubview(dot)
        }
        observe()
    }

    /// `staysOpen` keeps the popover for a screenshot and does not take the focus.
    func showPopover(staysOpen: Bool = false) {
        guard let button = item.button, !popover.isShown else { return }
        popover.behavior = staysOpen ? .applicationDefined : .transient
        if !staysOpen { NSApp.activate() }
        // By default the popover copies the menu bar, which depends on the wallpaper.
        popover.appearance = NSApp.effectiveAppearance
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    @objc private func togglePopover() {
        popover.isShown ? popover.performClose(nil) : showPopover()
    }

    func popoverWillShow(_ notification: Notification) { model.isPopoverOpen = true }
    func popoverDidClose(_ notification: Notification) { model.isPopoverOpen = false }

    private func observe() {
        withObservationTracking {
            update(model.dashboard)
        } onChange: { [weak self] in
            Task { @MainActor in self?.observe() }
        }
    }

    private func update(_ dashboard: Dashboard) {
        guard let button = item.button else { return }
        button.title = dashboard.badge > 0 ? " \(dashboard.badge)" : ""
        dot.color = switch dashboard.attention {
        case .none: nil
        case .active: .systemBlue
        case .failure: .systemRed
        }
        button.layoutSubtreeIfNeeded()
        let imageFrame = (button.cell as? NSButtonCell)?.imageRect(forBounds: button.bounds) ?? .zero
        let top = button.isFlipped ? imageFrame.minY - 1 : imageFrame.maxY - 6
        dot.setFrameOrigin(NSPoint(x: imageFrame.maxX - 5, y: top))

        let status = switch dashboard.attention {
        case .none: ""
        case .active: String(localized: "An action is running")
        case .failure: String(localized: "New failure")
        }
        let count = String(localized: "\(dashboard.badge) pull requests need you")
        button.toolTip = [count, status].filter { !$0.isEmpty }.joined(separator: "\n")
        button.setAccessibilityLabel("Pulltide. " + [count, status].filter { !$0.isEmpty }.joined(separator: ". "))
    }

    /// Two waves: the tide of pull requests.
    private static let icon: NSImage = {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            let path = NSBezierPath()
            path.lineWidth = 1.7
            path.lineCapStyle = .round
            for y in [6.0, 11.5] {
                path.move(to: NSPoint(x: 1.5, y: y))
                path.curve(to: NSPoint(x: 9, y: y), controlPoint1: NSPoint(x: 4, y: y + 4.5), controlPoint2: NSPoint(x: 6.5, y: y + 4.5))
                path.curve(to: NSPoint(x: 16.5, y: y), controlPoint1: NSPoint(x: 11.5, y: y - 4.5), controlPoint2: NSPoint(x: 14, y: y - 4.5))
            }
            NSColor.black.setStroke()
            path.stroke()
            return true
        }
        image.isTemplate = true
        return image
    }()
}

/// A colored dot over the template icon, so macOS can still tint the icon itself.
private final class DotView: NSView {
    var color: NSColor? { didSet { needsDisplay = true } }

    override func draw(_ dirtyRect: NSRect) {
        guard let color else { return }
        color.setFill()
        NSBezierPath(ovalIn: bounds).fill()
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
