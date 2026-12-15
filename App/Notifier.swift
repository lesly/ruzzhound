import AppKit
import RuzzhoundCore
import UserNotifications

/// Always warns when protection stops working. Tells about single blocked connections only if the user asked for it.
@MainActor
final class Notifier {
    static let blockedKey = "notifyBlockedConnections"

    private var failedChecks = 0
    private var wasActive = false
    private var lastEventID: Int?
    private var lastNotice: [String: Date] = [:]
    private static let quietTime: TimeInterval = 60 * 60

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

        let previousID = lastEventID
        lastEventID = events.last?.id ?? lastEventID
        // Nothing to compare with on the first look: those events are old news.
        guard UserDefaults.standard.bool(forKey: Self.blockedKey), let previousID else { return }
        for event in events where event.id > previousID && event.kind == .connection { announce(event) }
    }

    /// Some apps try again every minute, so each app gets at most one notification an hour.
    private func announce(_ event: BlockedEvent) {
        let app = event.appLabel ?? "An app"
        if let last = lastNotice[app], Date().timeIntervalSince(last) < Self.quietTime { return }
        lastNotice[app] = Date()
        send(
            title: "\(app) was blocked", body: "It tried to reach \(event.destination) in \(event.country.name) (\(event.purpose)). \(event.outcome).", id: "blocked-\(app)",
            image: event.appIcon.flatMap(Self.pngFile))
    }

    /// macOS always shows our own icon on the left of a notification. The blocked app's icon goes on the right.
    static func pngFile(of icon: NSImage) -> URL? {
        let size = 256
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
            isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        icon.draw(in: CGRect(x: 0, y: 0, width: size, height: size))
        NSGraphicsContext.restoreGraphicsState()
        // macOS moves the file into its own storage when the notification is sent.
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).png")
        guard let png = bitmap.representation(using: .png, properties: [:]), (try? png.write(to: file)) != nil else { return nil }
        return file
    }

    private func send(title: String, body: String, id: String, image: URL? = nil) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        if let image, let attachment = try? UNNotificationAttachment(identifier: "app", url: image) {
            content.attachments = [attachment]
        }
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
    }
}
