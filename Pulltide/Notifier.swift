import AppKit
import PulltideKit
import UserNotifications

final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    private let center = UNUserNotificationCenter.current()

    override init() {
        super.init()
        center.delegate = self
    }

    func requestPermission() {
        Task { _ = try? await center.requestAuthorization(options: [.alert, .sound]) }
    }

    func deliver(_ events: [NotificationEvent]) {
        for event in events {
            let content = UNMutableNotificationContent()
            content.title = Self.title(event)
            content.body = event.title
            content.subtitle = event.number.map { "\(event.repository) #\($0)" } ?? event.repository
            content.sound = .default
            content.threadIdentifier = event.repository
            content.userInfo = ["url": event.url.absoluteString]
            center.add(UNNotificationRequest(identifier: event.id, content: content, trigger: nil))
        }
    }

    private static func title(_ event: NotificationEvent) -> String {
        switch event.kind {
        case .reviewRequested: String(localized: "\(event.author ?? "") requests your review")
        case .ciFailed: String(localized: "CI failed")
        case .approved: String(localized: "Pull request approved")
        case .changesRequested: String(localized: "Changes requested")
        case .manualRunFinished:
            switch event.runState {
            case .succeeded: String(localized: "Workflow succeeded")
            case .failed: String(localized: "Workflow failed")
            case .cancelled: String(localized: "Workflow cancelled")
            default: String(localized: "Workflow finished")
            }
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier,
              let text = response.notification.request.content.userInfo["url"] as? String,
              let url = URL(string: text), url.scheme == "https" else { return }
        await MainActor.run { _ = NSWorkspace.shared.open(url) }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
