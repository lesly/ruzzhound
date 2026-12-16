import Foundation
import Security

/// An app that the user does not let connect to anything. Recognized by its maker's signature, so it stays blocked after
/// an update, a new name or a move to another folder.
public struct BlockedApp: Codable, Hashable, Sendable {
    public let key: String
    public let name: String

    public init(key: String, name: String) {
        self.key = key
        self.name = name
    }

    /// Nil for parts of macOS, which other apps need, and for Ruzzhound itself.
    public init?(path: String) {
        let key = Self.key(forPath: path)
        guard !key.hasPrefix("com.apple."), !key.hasPrefix("\(Identity.teamID) \(Identity.appID)"), !path.hasPrefix("/System/")
        else { return nil }
        let file = URL(fileURLWithPath: path)
        self.init(key: key, name: (file.pathExtension == "app" ? file.deletingPathExtension() : file).lastPathComponent)
    }

    /// Maker and identifier, or where the app is when its maker did not sign it.
    public static func key(forPath path: String) -> String {
        var code: SecStaticCode?
        var details: CFDictionary?
        guard SecStaticCodeCreateWithPath(URL(fileURLWithPath: path) as CFURL, [], &code) == errSecSuccess, let code,
              SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &details) == errSecSuccess,
              let signed = details as? [CFString: Any], let identifier = signed[kSecCodeInfoIdentifier] as? String
        else { return path }
        if let team = signed[kSecCodeInfoTeamIdentifier] as? String { return "\(team) \(identifier)" }
        // Apple's own code has no team. An app that only claims an Apple name is not signed by Apple.
        var requirement: SecRequirement?
        guard identifier.hasPrefix("com.apple."),
              SecRequirementCreateWithString("anchor apple" as CFString, [], &requirement) == errSecSuccess,
              SecStaticCodeCheckValidity(code, SecCSFlags(rawValue: kSecCSBasicValidateOnly), requirement) == errSecSuccess
        else { return path }
        return identifier
    }
}
