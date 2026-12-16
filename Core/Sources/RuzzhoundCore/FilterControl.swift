import Foundation

/// XPC interface of the extension. Both sides check the other's code signature before any message is accepted.
@objc public protocol FilterControl {
    func status(reply: @escaping (Data) -> Void)
    /// Replies with nil on success, or with the reason it failed.
    func setPolicy(_ policy: Data, reply: @escaping (String?) -> Void)
    func updateDatabase(reply: @escaping (String?) -> Void)
    /// Only the rows that the caller's account may see. The same goes for clearing.
    func log(reply: @escaping (Data) -> Void)
    func clearLog(reply: @escaping () -> Void)
    /// Deletes everything the extension stored, just before uninstalling. If that fails, `setPolicy` puts it all back.
    func eraseData(reply: @escaping () -> Void)
}

/// What the extension reports about itself.
public struct FilterStatus: Codable, Equatable, Sendable {
    public var version: String
    public var connectionFilterRunning: Bool
    public var packetFilterRunning: Bool
    /// When the filter last caught the app's self test.
    public var selfTestPassed: Date?
    /// When the filter last judged any connection. Proves that macOS hands it traffic, even if another app stops the
    /// self test before it gets here.
    public var connectionSeen: Date?
    public var policy: Policy
    public var databaseUpdated: Date?
    public var isUpdating: Bool
    public var updateError: String?
    public var blockedConnectionsToday: Int
    public var blockedPacketsToday: Int

    public init(
        version: String, connectionFilterRunning: Bool, packetFilterRunning: Bool, selfTestPassed: Date?,
        connectionSeen: Date? = nil, policy: Policy,
        databaseUpdated: Date?, isUpdating: Bool = false, updateError: String? = nil,
        blockedConnectionsToday: Int = 0, blockedPacketsToday: Int = 0
    ) {
        self.version = version
        self.connectionFilterRunning = connectionFilterRunning
        self.packetFilterRunning = packetFilterRunning
        self.selfTestPassed = selfTestPassed
        self.connectionSeen = connectionSeen
        self.policy = policy
        self.databaseUpdated = databaseUpdated
        self.isUpdating = isUpdating
        self.updateError = updateError
        self.blockedConnectionsToday = blockedConnectionsToday
        self.blockedPacketsToday = blockedPacketsToday
    }
}
