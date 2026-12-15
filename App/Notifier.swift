import Foundation
import RuzzhoundCore

/// Always warns when protection stops working. Tells about single blocked connections only if the user asked for it.
@MainActor
final class Notifier {
    static let blockedKey = "notifyBlockedConnections"

    private var failedChecks = 0
    private var wasActive = false
    private var lastEventID: Int?
    private var lastNotice: [String: Date] = [:]
    private static let quietTime: TimeInterval = 60 * 60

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
                BannerPresenter.shared.show(.init(title: "Ruzzhound needs your attention", message: reason, staysOpen: true))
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
        BannerPresenter.shared.show(.init(
            icon: event.appIcon, title: "\(app) was blocked",
            message: "Tried to reach \(event.destination) in \(event.country.name). \(event.outcome)."))
    }
}
