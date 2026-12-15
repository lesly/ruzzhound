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

    /// The app repeats its self test every few minutes. An older pass no longer proves anything.
    public static let selfTestValidFor: TimeInterval = 15 * 60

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
            self = .problem("No country is selected, so nothing is blocked.")
        } else if let updated = status!.databaseUpdated {
            self = now.timeIntervalSince(updated) > Self.staleAfter
                ? .problem("Still blocking, but the country lists are more than two weeks old.") : .active
        } else {
            self = .problem("The country lists are missing, so nothing is blocked.")
        }
    }

    private static func filterProblem(_ status: FilterStatus?, _ now: Date) -> String? {
        guard let status else { return "The network filter is not answering." }
        guard status.connectionFilterRunning else { return "The network filter is not running." }
        guard let passed = status.selfTestPassed, abs(now.timeIntervalSince(passed)) < selfTestValidFor else {
            return "The network filter did not pass its self test."
        }
        return nil
    }
}
