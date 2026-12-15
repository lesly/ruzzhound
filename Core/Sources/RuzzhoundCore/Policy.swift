import Foundation

/// What the user chose to block.
public struct Policy: Codable, Equatable, Sendable {
    public var countries: Set<Country>

    public init(countries: Set<Country> = Country.enabledByDefault) { self.countries = countries }

    public init(contentsOf url: URL) throws {
        self = try JSONDecoder().decode(Policy.self, from: Data(contentsOf: url))
    }

    public func write(to url: URL) throws {
        try JSONEncoder().encode(self).write(to: url, options: .atomic)
    }
}
