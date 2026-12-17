import Foundation

/// Finds a country by the name of a site, wherever its server is. Catches a .ru site that is hosted in Germany.
/// The endings are fixed. The sites under other endings come from sites.txt, which the extension keeps up to date.
public struct SiteNames: Equatable, Sendable {
    public struct Refused: Error, Equatable, CustomStringConvertible {
        public let description: String
    }

    public let updated: Date
    private let sites: [String: Country]

    public var count: Int { sites.count }

    /// Endings that belong to a country. The ones in another alphabet travel as "xn--".
    private static let endings: [String: Country] = [
        "ru": .russia, "su": .russia, "moscow": .russia, "tatar": .russia, "yandex": .russia,
        // The Cyrillic endings for Russia (rf), rus, children (deti) and Moscow.
        "xn--p1ai": .russia, "xn--p1acf": .russia, "xn--d1acj3b": .russia, "xn--80adxhks": .russia,
        "by": .belarus, "xn--90ais": .belarus,
        "ir": .iran, "xn--mgba3a4f16a": .iran,
        "kp": .northKorea,
    ]

    /// A site includes the names under it: yandex.com.tr also catches mc.yandex.com.tr, and never another .com.tr site.
    public func country(of name: String) -> Country? {
        let parts = name.lowercased().split(separator: ".")
        guard parts.count > 1, let ending = parts.last else { return nil }
        if let country = Self.endings[String(ending)] { return country }
        return (0...(parts.count - 2)).lazy.compactMap { sites[parts[$0...].joined(separator: ".")] }.first
    }

    // MARK: File format
    // A header with the date, a "[RU]" section for each country with one site on a line, and an end marker that proves
    // the file is complete. Lines that start with "#" say who the sites belong to.

    private static let header = "ruzzhound-sites 1 "
    private static let maxSites = 20_000

    /// Strict, like ZoneFile: one bad line refuses the whole file.
    public init(text: String) throws {
        var lines = text.split(whereSeparator: \.isNewline)[...]
        guard let first = lines.popFirst(), first.hasPrefix(Self.header), let seconds = Int(first.dropFirst(Self.header.count))
        else { throw Refused(description: "bad header") }
        guard lines.popLast() == "end" else { throw Refused(description: "the file is incomplete") }

        var sites: [String: Country] = [:]
        var country: Country?
        for line in lines where !line.hasPrefix("#") {
            if line.hasPrefix("["), line.hasSuffix("]") {
                country = Country(rawValue: String(line.dropFirst().dropLast()))
                if country == nil { throw Refused(description: "\(line.prefix(80)) is not a country") }
                continue
            }
            guard let country else { throw Refused(description: "a site outside a section") }
            let site = String(line)
            try Self.check(site)
            sites[site] = country
        }
        guard sites.values.contains(.russia) else { throw Refused(description: "the list is empty") }
        guard sites.count <= Self.maxSites else { throw Refused(description: "the list is far too long") }
        self.updated = Date(timeIntervalSince1970: TimeInterval(seconds))
        self.sites = sites
    }

    /// Refuses a new list that has less than half the sites of the last good one.
    public func checkShrink(from old: SiteNames?) throws {
        if let old, count * 2 < old.count { throw Refused(description: "the list lost more than half of its sites") }
    }

    /// Also for PropagandaSites.
    static func check(_ site: String) throws {
        let parts = site.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count > 1, site.utf8.count <= 253, parts.allSatisfy(isLabel) else {
            throw Refused(description: "\(site.prefix(80)) is not a site name")
        }
        // "com.tr" or "co.uk" would block every site under it. Ukraine is never a target.
        let isSharedEnding = parts.count == 2 && sharedEndings.contains(String(parts[0]))
        let isProtected = protected.contains { $0 == site || $0.hasSuffix("." + site) || site.hasSuffix("." + $0) }
        if isSharedEnding || isProtected || parts.last == "ua" { throw Refused(description: "\(site) must never be blocked") }
    }

    private static func isLabel(_ part: Substring) -> Bool {
        (1...63).contains(part.utf8.count) && part.first != "-" && part.last != "-"
            && part.utf8.allSatisfy { (97...122).contains($0) || (48...57).contains($0) || $0 == UInt8(ascii: "-") }
    }

    private static let sharedEndings: Set<String> = ["ac", "co", "com", "edu", "gov", "net", "org"]

    /// Everyday services, as a sanity check on the list. Also covers the names under them.
    private static let protected = [
        "akamai.net", "amazon.com", "amazonaws.com", "apple.com", "azure.com", "cloudflare.com", "cloudfront.net", "facebook.com",
        "fastly.net", "github.com", "github.io", "google.com", "googleapis.com", "gstatic.com", "icloud.com", "instagram.com",
        "ipdeny.com", "leslyg.com", "ruzzhound.com", "microsoft.com", "mozilla.org", "signal.org", "telegram.org", "whatsapp.com", "whatsapp.net",
        "wikipedia.org", "windows.net", "youtube.com",
    ]
}
