/// A country Ruzzhound can block, keyed by ISO 3166-1 alpha-2 code. Add a case here to support another one.
public enum Country: String, Codable, CaseIterable, Sendable, Identifiable {
    case russia = "RU"
    case belarus = "BY"
    case iran = "IR"
    case northKorea = "KP"

    public var id: String { rawValue }

    public var name: String {
        switch self {
        case .russia: "Russia"
        case .belarus: "Belarus"
        case .iran: "Iran"
        case .northKorea: "North Korea"
        }
    }

    /// IPdeny publishes no IPv6 list for North Korea, so a 404 there is normal.
    public var mayLackIPv6: Bool { self == .northKorea }

    public static let enabledByDefault: Set<Country> = [.russia, .belarus]
}
