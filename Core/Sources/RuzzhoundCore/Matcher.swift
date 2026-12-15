/// Immutable lookup for the countries that are switched on. Safe to share between threads.
public final class Matcher: Sendable {
    private let countries: [(country: Country, ranges: CountryDatabase.Ranges)]

    /// `extra` adds to the main list. It never takes anything away from it.
    public init(database: CountryDatabase, extra: CountryDatabase? = nil, enabled: Set<Country>) {
        countries = Country.allCases.compactMap { country in
            guard enabled.contains(country), var ranges = database.ranges[country] else { return nil }
            if let more = extra?.ranges[country] {
                ranges.v4 = CIDRTable(ranges.v4.blocks + more.v4.blocks)
                ranges.v6 = CIDRTable(ranges.v6.blocks + more.v6.blocks)
            }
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
