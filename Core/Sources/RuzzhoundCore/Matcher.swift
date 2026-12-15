/// Immutable lookup for the countries that are switched on. Safe to share between threads.
public final class Matcher: Sendable {
    private let countries: [(country: Country, ranges: CountryDatabase.Ranges)]

    public init(database: CountryDatabase, enabled: Set<Country>) {
        countries = Country.allCases.compactMap { country in
            guard enabled.contains(country), let ranges = database.ranges[country] else { return nil }
            return (country, ranges)
        }
    }

    public func country(of address: IPAddress) -> Country? {
        switch address {
        case .v4(let v4): countries.first { $0.ranges.v4.contains(v4) }?.country
        case .v6(let v6): countries.first { $0.ranges.v6.contains(v6) }?.country
        }
    }
}
