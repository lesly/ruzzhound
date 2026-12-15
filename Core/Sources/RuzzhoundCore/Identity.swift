import Foundation

/// Names shared by the app and the system extension.
public enum Identity {
    public static let teamID = "8YHJ6KMT8P"
    public static let appID = "com.leslygarreau.ruzzhound"
    public static let filterID = "com.leslygarreau.ruzzhound.filter"
    /// Must match NEMachServiceName in the extension's Info.plist, and start with the shared app group.
    public static let machService = "\(teamID).\(filterID)"
    /// Root-owned folder written only by the extension.
    public static let dataFolder = URL(fileURLWithPath: "/Library/Application Support/Ruzzhound", isDirectory: true)

    /// Reserved for documentation (RFC 5737), so it leads nowhere. The filter always drops it, which lets the app check
    /// that the filter really works without sending anything to a blocked country.
    public static let selfTestAddress = "192.0.2.77"

    /// Code signing requirement for the other side of the XPC connection.
    public static func requirement(for identifier: String) -> String {
        "anchor apple generic and identifier \"\(identifier)\" and certificate leaf[subject.OU] = \"\(teamID)\""
    }
}
