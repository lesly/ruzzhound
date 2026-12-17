import Foundation

/// The one state the interface shows. Built from what the extension reports, never from the user's preference alone.
public enum Protection: Equatable, Sendable {
    case active
    case paused
    case permissionRequired
    case starting
    case problem(String)

    /// Lists older than this still block, but the user should know that updates keep failing.
    public static let staleAfter: TimeInterval = 14 * 24 * 60 * 60

    public static let oldLists = "Still blocking, but the country lists are more than two weeks old."

    /// The app repeats its self test every few minutes. Older proof that the filter works no longer counts.
    public static let proofValidFor: TimeInterval = 15 * 60

    public init(
        isInstalled: Bool, needsApproval: Bool, isEnabled: Bool, isStarting: Bool, status: FilterStatus?,
        now: Date = Date()
    ) {
        if needsApproval || !isInstalled {
            self = .permissionRequired
        } else if !isEnabled {
            self = .paused
        } else if let reason = Self.filterProblem(status, now) {
            self = isStarting ? .starting : .problem(reason)
        } else if status!.policy.countries.isEmpty {
            let policy = status!.policy
            let others = [policy.blocksPropaganda ? "propaganda sites" : nil, policy.blockedApps.isEmpty ? nil : "the apps that you blocked"]
                .compactMap { $0 }
            self = .problem(others.isEmpty
                ? "No country is selected, so nothing is blocked."
                : "No country is selected. Only \(others.joined(separator: " and ")) are stopped.")
        } else if let updated = status!.databaseUpdated {
            self = now.timeIntervalSince(updated) > Self.staleAfter
                ? .problem(Self.oldLists) : .active
        } else {
            self = .problem("The country lists are missing, so nothing is blocked.")
        }
    }

    private static func filterProblem(_ status: FilterStatus?, _ now: Date) -> String? {
        guard let status else { return "The network filter is not answering." }
        guard status.connectionFilterRunning else { return "The network filter is not running." }
        let hasProof = [status.selfTestPassed, status.connectionSeen].contains {
            $0.map { abs(now.timeIntervalSince($0)) < proofValidFor } ?? false
        }
        guard hasProof else { return "The network filter does not see any connections." }
        return status.packetFilterRunning ? nil : "Only new connections are blocked. Those already open can continue."
    }
}
