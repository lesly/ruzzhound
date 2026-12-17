import Foundation
import RuzzhoundCore

/// Always warns when protection stops working. Tells about single blocked connections only if the user asked for it.
@MainActor
final class Notifier {
    static let blockedKey = "notifyBlockedConnections"

    private var failedChecks = 0
    private var hasWarned = false
    /// Blocks from before the app started are old news.
    private var lastLook = Date()
    private var lastNotice: [String: Date] = [:]
    private static let quietTime: TimeInterval = 60 * 60

    func update(protection: Protection, events: [BlockedEvent]) {
        switch protection {
        case .active, .paused:
            failedChecks = 0
            hasWarned = false
        case .problem(let reason):
            failedChecks += 1
            // Two checks in a row, so a restart of the filter does not raise a false alarm. The setup guide says it itself.
            if !hasWarned, failedChecks >= 2, !WindowPresenter.shared.isOpen(.setup) {
                hasWarned = true
                BannerPresenter.shared.show(.init(title: "Ruzzhound needs your attention", message: reason, staysOpen: true))
            }
        case .permissionRequired, .starting:
            failedChecks = 0
        }

        announceNew(events)
    }

    func announceNew(_ events: [BlockedEvent]) {
        let previous = lastLook
        lastLook = max(previous, events.last?.date ?? previous)
        guard Self.tellsAboutBlocks else { return }
        for event in events where event.date > previous && event.kind == .connection { announce(event) }
    }

    static var tellsAboutBlocks: Bool { UserDefaults.standard.bool(forKey: blockedKey) }

    /// Some apps try again every minute, so each app gets at most one notification an hour.
    /// None for an app that the user blocked: that is no news.
    private func announce(_ event: BlockedEvent) {
        guard !event.isAppBlock else { return }
        let app = event.appLabel ?? "An app"
        if let last = lastNotice[app], Date().timeIntervalSince(last) < Self.quietTime { return }
        lastNotice[app] = Date()
        // Blocked by name, the server itself can be anywhere.
        let place = event.country.map { event.isByName == true ? ", a site from \($0.name)" : " in \($0.name)" }
            ?? event.network.map { " (\($0))" } ?? ""
        BannerPresenter.shared.show(.init(
            icon: event.appIcon, title: "\(app) was blocked",
            message: "Tried to reach \(event.destination)\(place). \(event.outcome)."))
    }
}
