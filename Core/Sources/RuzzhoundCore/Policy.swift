import Foundation

/// What the user chose to block.
public struct Policy: Codable, Equatable, Sendable {
    public var countries: Set<Country>
    /// Also block by site name, see SiteNames.
    public var usesSiteNames: Bool

    public init(countries: Set<Country> = Country.enabledByDefault, usesSiteNames: Bool = true) {
        self.countries = countries
        self.usesSiteNames = usesSiteNames
    }

    /// Choices saved by 1.0.1 and older do not mention site names.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        countries = try values.decode(Set<Country>.self, forKey: .countries)
        usesSiteNames = try values.decodeIfPresent(Bool.self, forKey: .usesSiteNames) ?? true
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
