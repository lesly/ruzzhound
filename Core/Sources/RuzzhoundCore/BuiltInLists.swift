import Foundation

/// The country lists shipped inside the app, so protection works before the first download.
public enum BuiltInLists {
    /// When the lists were downloaded. scripts/refresh-lists.sh updates it.
    static let date = Date(timeIntervalSince1970: 1797422195)  // 2026-12-16

    public static func load() throws -> CountryDatabase {
        var ranges: [Country: CountryDatabase.Ranges] = [:]
        for country in Country.allCases {
            let v6 = try text(country, 6)
            guard let v4 = try text(country, 4), v6 != nil || country.mayLackIPv6 else {
                throw CocoaError(.fileNoSuchFile)
            }
            ranges[country] = .init(
                v4: try ZoneFile.parseIPv4(v4), v6: try v6.map(ZoneFile.parseIPv6) ?? CIDRTable())
        }
        return CountryDatabase(updated: date, ranges: ranges)
    }

    public static func loadExtra() throws -> CountryDatabase {
        guard let url = Bundle.module.url(forResource: "db-ip", withExtension: "txt", subdirectory: "Lists") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try CountryDatabase(contentsOf: url, mayLackCountries: true)
    }

    public static func loadSites() throws -> SiteNames {
        guard let url = Bundle.module.url(forResource: "sites", withExtension: "txt", subdirectory: "Lists") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try SiteNames(text: String(contentsOf: url, encoding: .utf8))
    }

    public static func loadPropaganda() throws -> PropagandaSites {
        guard let url = Bundle.module.url(forResource: "propaganda", withExtension: "txt", subdirectory: "Lists") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try PropagandaSites(text: String(contentsOf: url, encoding: .utf8))
    }

    private static func text(_ country: Country, _ family: Int) throws -> String? {
        guard let url = Bundle.module.url(
            forResource: "\(country.rawValue.lowercased())-\(family)", withExtension: "zone", subdirectory: "Lists")
        else { return nil }
        return try String(contentsOf: url, encoding: .utf8)
    }
}
