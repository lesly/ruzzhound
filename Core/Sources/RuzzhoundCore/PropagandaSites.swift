import Foundation

/// Propaganda sites that a government, the EU or a known research team named in public, wherever their servers are.
/// propaganda.txt comes from data/propaganda.json, checked again every Monday by scripts/make-propaganda.py.
public struct PropagandaSites: Equatable, Sendable {
    public let updated: Date
    private let sites: [String: String]

    public var count: Int { sites.count }

    /// What the site belongs to, such as "Pravda network". A site includes the names under it.
    public func network(of name: String) -> String? {
        let parts = name.lowercased().split(separator: ".")
        guard parts.count > 1 else { return nil }
        return (0...(parts.count - 2)).lazy.compactMap { sites[parts[$0...].joined(separator: ".")] }.first
    }

    private static let header = "ruzzhound-propaganda 1 "
    private static let maxSites = 5_000

    /// The format of sites.txt, with the name of a network between the brackets. One bad line refuses the whole file.
    public init(text: String) throws {
        typealias Refused = SiteNames.Refused
        var lines = text.split(whereSeparator: \.isNewline)[...]
        guard let first = lines.popFirst(), first.hasPrefix(Self.header), let seconds = Int(first.dropFirst(Self.header.count))
        else { throw Refused(description: "bad header") }
        guard lines.popLast() == "end" else { throw Refused(description: "the file is incomplete") }

        var sites: [String: String] = [:]
        var network: String?
        for line in lines where !line.hasPrefix("#") {
            if line.hasPrefix("["), line.hasSuffix("]") {
                let name = String(line.dropFirst().dropLast())
                guard (1...40).contains(name.count), name.allSatisfy({ $0.isLetter || $0.isNumber || $0 == " " }) else {
                    throw Refused(description: "\(line.prefix(80)) is not a name")
                }
                network = name
                continue
            }
            guard let network else { throw Refused(description: "a site outside a section") }
            let site = String(line)
            try SiteNames.check(site)
            sites[site] = network
        }
        guard !sites.isEmpty else { throw Refused(description: "the list is empty") }
        guard sites.count <= Self.maxSites else { throw Refused(description: "the list is far too long") }
        self.updated = Date(timeIntervalSince1970: TimeInterval(seconds))
        self.sites = sites
    }

    /// Refuses a new list that has less than half the sites of the last good one.
    public func checkShrink(from old: PropagandaSites?) throws {
        if let old, count * 2 < old.count { throw SiteNames.Refused(description: "the list lost more than half of its sites") }
    }
}
