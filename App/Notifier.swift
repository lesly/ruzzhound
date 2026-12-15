import Foundation
import RuzzhoundCore
import UserNotifications

/// Always warns when protection stops working. Tells about single blocked connections only if the user asked for it.
@MainActor
final class Notifier {
    static let blockedKey = "notifyBlockedConnections"

    private var failedChecks = 0
    private var wasActive = false
    private var lastEventID: Int?

    static func requestPermission() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    func update(protection: Protection, events: [BlockedEvent]) {
        switch protection {
        case .active:
            failedChecks = 0
            wasActive = true
        case .problem(let reason):
            failedChecks += 1
            // Two checks in a row, so a restart of the filter does not raise a false alarm.
            if wasActive, failedChecks == 2 {
                wasActive = false
                send(title: "Ruzzhound needs your attention", body: reason, id: "protection")
            }
        case .paused, .permissionRequired, .starting:
            failedChecks = 0
        }

        let newest = events.last { $0.kind == .connection }
        defer { lastEventID = newest?.id ?? lastEventID }
        guard UserDefaults.standard.bool(forKey: Self.blockedKey), let lastEventID, let newest, newest.id > lastEventID
        else { return }
        send(
            title: "Connection to \(newest.country.name) blocked",
            body: "\(newest.app ?? "An app") tried to reach \(newest.address).", id: "blocked")
    }

    private func send(title: String, body: String, id: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
    }
}
