import Foundation

/// What the user chose to block.
public struct Policy: Codable, Equatable, Sendable {
    public var countries: Set<Country>
    /// Also block by site name, see SiteNames.
    public var usesSiteNames: Bool
    /// Sites and addresses that the user lets through for every app, whatever the lists say.
    public private(set) var unblocked: Set<String>

    public init(countries: Set<Country> = Country.enabledByDefault, usesSiteNames: Bool = true, unblocked: Set<String> = []) {
        self.countries = countries
        self.usesSiteNames = usesSiteNames
        self.unblocked = Set(unblocked.map(Self.key))
    }

    /// Choices saved by 1.0.1 and older have only the countries.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        countries = try values.decode(Set<Country>.self, forKey: .countries)
        usesSiteNames = try values.decodeIfPresent(Bool.self, forKey: .usesSiteNames) ?? true
        unblocked = try values.decodeIfPresent(Set<String>.self, forKey: .unblocked) ?? []
    }

    // MARK: Unblocked sites

    /// One spelling for each site or address.
    private static func key(_ destination: String) -> String {
        IPAddress(destination)?.description
            ?? destination.lowercased().split(separator: ".", omittingEmptySubsequences: true).joined(separator: ".")
    }

    public mutating func setUnblocked(_ destination: String, _ isUnblocked: Bool) {
        if isUnblocked { unblocked.insert(Self.key(destination)) } else { unblocked.remove(Self.key(destination)) }
    }

    /// An unblocked site includes the names under it: example.ru also lets api.example.ru through, not the other way round.
    public func isUnblocked(_ destination: String) -> Bool {
        if unblocked.isEmpty { return false }
        let key = Self.key(destination)
        if unblocked.contains(key) { return true }
        if IPAddress(key) != nil { return false }
        let parts = key.split(separator: ".")
        return parts.count > 2 && (1...(parts.count - 2)).contains { unblocked.contains(parts[$0...].joined(separator: ".")) }
    }

    /// The country of a site name, if the user blocks it.
    public func country(ofSite name: String) -> Country? {
        guard usesSiteNames, let country = SiteNames.country(of: name), countries.contains(country) else { return nil }
        return country
    }

    public init(contentsOf url: URL) throws {
        self = try JSONDecoder().decode(Policy.self, from: Data(contentsOf: url))
    }

    public func write(to url: URL) throws {
        try JSONEncoder().encode(self).write(to: url, options: .atomic)
    }
}
