import Foundation

/// What the user chose to block.
public struct Policy: Codable, Equatable, Sendable {
    public var countries: Set<Country>
    /// Also block by site name, see SiteNames.
    public var usesSiteNames: Bool
    /// Also block propaganda sites, see PropagandaSites. Off until the user turns it on.
    public var blocksPropaganda: Bool
    /// Sites and addresses that the user lets through for every app, whatever the lists say.
    public private(set) var unblocked: Set<String>
    /// Apps that may not connect to anything outside this Mac, whatever the country.
    public private(set) var blockedApps: Set<BlockedApp>

    public init(
        countries: Set<Country> = Country.enabledByDefault, usesSiteNames: Bool = true, blocksPropaganda: Bool = false,
        unblocked: Set<String> = [], blockedApps: Set<BlockedApp> = []
    ) {
        self.countries = countries
        self.usesSiteNames = usesSiteNames
        self.blocksPropaganda = blocksPropaganda
        self.unblocked = Set(unblocked.map(Self.key))
        self.blockedApps = blockedApps
    }

    /// Choices saved by 1.0.1 and older have only the countries, those before 1.1 have no apps,
    /// and those before 1.2 say nothing about propaganda.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        countries = try values.decode(Set<Country>.self, forKey: .countries)
        usesSiteNames = try values.decodeIfPresent(Bool.self, forKey: .usesSiteNames) ?? true
        blocksPropaganda = try values.decodeIfPresent(Bool.self, forKey: .blocksPropaganda) ?? false
        unblocked = try values.decodeIfPresent(Set<String>.self, forKey: .unblocked) ?? []
        blockedApps = try values.decodeIfPresent(Set<BlockedApp>.self, forKey: .blockedApps) ?? []
    }

    // MARK: Blocked apps

    public func blocks(appWithKey key: String) -> Bool { blockedApps.contains { $0.key == key } }

    public mutating func setBlocked(_ app: BlockedApp, _ isBlocked: Bool) {
        blockedApps = blockedApps.filter { $0.key != app.key }
        if isBlocked { blockedApps.insert(app) }
    }

    // MARK: Unblocked sites

    /// One spelling for each site or address.
    private static func key(_ destination: String) -> String {
        IPAddress(destination)?.description
            ?? destination.lowercased().split(separator: ".", omittingEmptySubsequences: true).joined(separator: ".")
    }

    /// Blocking a name again also removes the sites above it, because those are what let it through.
    public mutating func setUnblocked(_ destination: String, _ isUnblocked: Bool) {
        if isUnblocked { unblocked.insert(Self.key(destination)) } else { unblocked.subtract(Self.spellings(destination)) }
    }

    /// An unblocked site includes the names under it: example.ru also lets api.example.ru through, not the other way round.
    public func isUnblocked(_ destination: String) -> Bool {
        !unblocked.isEmpty && !unblocked.isDisjoint(with: Self.spellings(destination))
    }

    /// The entry that lets this destination through, as the user saved it.
    public func unblockedEntry(for destination: String) -> String? { Self.spellings(destination).first(where: unblocked.contains) }

    /// For a row in the log: its site or its address can be what lets it through.
    public func isUnblocked(_ event: BlockedEvent) -> Bool { isUnblocked(event.destination) || isUnblocked(event.address) }

    /// Blocking a row again removes both, or the address would still let its site through.
    public mutating func setUnblocked(_ event: BlockedEvent, _ isUnblocked: Bool) {
        setUnblocked(event.destination, isUnblocked)
        if !isUnblocked { setUnblocked(event.address, false) }
    }

    /// The entries that let this destination through: itself, and for a name every site above it.
    private static func spellings(_ destination: String) -> [String] {
        let key = key(destination)
        let parts = key.split(separator: ".")
        if parts.count < 3 || IPAddress(key) != nil { return [key] }
        return (0...(parts.count - 2)).map { parts[$0...].joined(separator: ".") }
    }

    /// The country of a site name, if the user blocks it.
    public func country(ofSite name: String, in names: SiteNames?) -> Country? {
        guard usesSiteNames, let country = names?.country(of: name), countries.contains(country) else { return nil }
        return country
    }

    /// The network a propaganda site belongs to, if the user blocks those.
    public func network(ofSite name: String, in sites: PropagandaSites?) -> String? {
        blocksPropaganda ? sites?.network(of: name) : nil
    }

    public init(contentsOf url: URL) throws {
        self = try JSONDecoder().decode(Policy.self, from: Data(contentsOf: url))
    }

    public func write(to url: URL) throws {
        try JSONEncoder().encode(self).write(to: url, options: .atomic)
    }
}
