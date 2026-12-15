import Foundation

/// What someone sends when they report an app: public facts about the app, and the country it was blocked for. There is
/// no room here for a site, a time, or anything about the person or the Mac. server/reports.py accepts exactly this.
public struct AppReport: Codable, Equatable, Sendable {
    public let app: String
    public let bundle: String
    public let developer: String
    public let team: String
    public let country: Country

    /// Stands in for the developer of an app from the Mac App Store.
    public static let storeDeveloper = "Not named (Mac App Store app)"

    /// Nil when a value is not what the server accepts.
    public init?(app: String, bundle: String, developer: String, team: String, country: Country) {
        guard Self.isName(app), Self.isName(developer),
              (3...155).contains(bundle.utf8.count), bundle.utf8.first.map(Self.isLetterOrDigit) == true,
              bundle.utf8.allSatisfy({ Self.isLetterOrDigit($0) || $0 == UInt8(ascii: ".") || $0 == UInt8(ascii: "-") }),
              team.utf8.count == 10, team.utf8.allSatisfy({ Self.isLetterOrDigit($0) && !(97...122).contains($0) })
        else { return nil }
        self.app = app
        self.bundle = bundle
        self.developer = developer
        self.team = team
        self.country = country
    }

    /// The developer in the name of a certificate: "Developer ID Application: Example Ltd (ABCDE12345)".
    public static func developer(inCertificate name: String) -> String? {
        guard let start = name.range(of: "Developer ID Application: ")?.upperBound else { return nil }
        let rest = name[start...]
        guard rest.hasSuffix(")"), let end = rest.range(of: " (", options: .backwards)?.lowerBound else { return String(rest) }
        return String(rest[..<end])
    }

    private static func isLetterOrDigit(_ byte: UInt8) -> Bool {
        (48...57).contains(byte) || (65...90).contains(byte) || (97...122).contains(byte)
    }

    private static func isName(_ text: String) -> Bool {
        (1...80).contains(text.unicodeScalars.count) && text.unicodeScalars.allSatisfy {
            switch $0.properties.generalCategory {
            case .control, .format, .lineSeparator, .paragraphSeparator, .surrogate: false
            default: $0 != "<" && $0 != ">"
            }
        }
    }
}
