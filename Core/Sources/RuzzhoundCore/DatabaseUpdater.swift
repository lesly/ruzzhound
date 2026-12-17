import Foundation

/// Downloads the country lists from IPdeny, and the second list and the site names from Ruzzhound's own website. A list
/// that fails its checks leaves the one in use that was there.
public struct DatabaseUpdater: Sendable {
    public struct Failure: Error, CustomStringConvertible {
        public let description: String
        public init(_ description: String) { self.description = description }
    }

    /// Returns the file's text, or nil when the server says it does not exist.
    public typealias Fetch = @Sendable (URL) async throws -> String?

    public static let refreshInterval: TimeInterval = 24 * 60 * 60
    static let maxFileSize = 4_000_000

    let fetch: Fetch
    let pause: Duration

    public init(pause: Duration = .milliseconds(700), fetch: @escaping Fetch = DatabaseUpdater.download) {
        self.fetch = fetch
        self.pause = pause
    }

    public static func url(for country: Country, ipv6: Bool) -> URL {
        let code = country.rawValue.lowercased()
        let folder = ipv6 ? "ipv6/ipaddresses/aggregated" : "ipblocks/data/aggregated"
        return URL(string: "https://www.ipdeny.com/\(folder)/\(code)-aggregated.zone")!
    }

    /// Made from DB-IP Lite every week by scripts/make-extra-lists.py.
    public static let extraURL = URL(string: "https://ruzzhound.com/lists/db-ip.txt")!

    public func updateExtra(from current: CountryDatabase?) async throws -> CountryDatabase {
        guard let text = try await fetch(Self.extraURL) else { throw Failure("the list was not found") }
        do {
            let new = try CountryDatabase(serialized: text, mayLackCountries: true)
            // Only Russia is large enough there for this check to mean something.
            if let old = current?.ranges[.russia], let russia = new.ranges[.russia] {
                try ZoneFile.checkShrink(from: old.v4, to: russia.v4)
                try ZoneFile.checkShrink(from: old.v6, to: russia.v6)
            }
            return new
        } catch {
            throw Failure(String(describing: error))
        }
    }

    /// Sites under endings that belong to no country. Kept by hand in this repository, in Resources/Lists/sites.txt.
    public static let sitesURL = URL(string: "https://ruzzhound.com/lists/sites.txt")!

    /// Returns the file's text too, because that is what gets saved.
    public func updateSites(from current: SiteNames?) async throws -> (names: SiteNames, text: String) {
        guard let text = try await fetch(Self.sitesURL) else { throw Failure("the list was not found") }
        do {
            let new = try SiteNames(text: text)
            try new.checkShrink(from: current)
            return (new, text)
        } catch {
            throw Failure(String(describing: error))
        }
    }

    /// Made from data/propaganda.json every week by scripts/make-propaganda.py.
    public static let propagandaURL = URL(string: "https://ruzzhound.com/lists/propaganda.txt")!

    public func updatePropaganda(from current: PropagandaSites?) async throws -> (sites: PropagandaSites, text: String) {
        guard let text = try await fetch(Self.propagandaURL) else { throw Failure("the list was not found") }
        do {
            let new = try PropagandaSites(text: text)
            try new.checkShrink(from: current)
            return (new, text)
        } catch {
            throw Failure(String(describing: error))
        }
    }

    public struct Update: Sendable {
        public var database: CountryDatabase
        /// The countries that kept their old list, and why.
        public var problem: String?
    }

    /// Each country stands alone: a broken list for one does not hold back the others. The date only moves when every
    /// country in `needed` is fresh, so the app still warns when one of those gets old.
    public func update(from current: CountryDatabase?, needed: Set<Country>, now: Date = Date()) async throws -> Update {
        var ranges = current?.ranges ?? [:]
        var fresh: Set<Country> = []
        var problems: [String] = []
        for country in Country.allCases {
            do {
                ranges[country] = try await download(country, old: current?.ranges[country])
                fresh.insert(country)
            } catch let problem as ZoneFile.Problem {
                problems.append("\(country.name): \(problem)")
            } catch let failure as Failure {
                problems.append("\(country.name): \(failure)")
            } catch {
                problems.append("\(country.name): \(error.localizedDescription)")
                // Without internet, or when the server cannot be found, the other countries would fail in the same way. A
                // timeout says nothing about them.
                let noServer: [URLError.Code] = [.notConnectedToInternet, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed]
                if let code = (error as? URLError)?.code, noServer.contains(code) { break }
            }
        }
        let problem = problems.isEmpty ? nil : problems.joined(separator: ", ")
        guard !fresh.isEmpty, ranges.count == Country.allCases.count else { throw Failure(problem ?? "nothing was downloaded") }
        let updated = fresh.isSuperset(of: needed) ? now : current?.updated ?? .distantPast
        return Update(database: CountryDatabase(updated: updated, ranges: ranges), problem: problem)
    }

    private func download(_ country: Country, old: CountryDatabase.Ranges?) async throws -> CountryDatabase.Ranges {
        let v4 = try await table(for: country, ipv6: false, parse: ZoneFile.parseIPv4)
        let v6 = try await table(for: country, ipv6: true, parse: ZoneFile.parseIPv6)
        if let old {
            try ZoneFile.checkShrink(from: old.v4, to: v4)
            try ZoneFile.checkShrink(from: old.v6, to: v6)
        }
        return .init(v4: v4, v6: v6)
    }

    private func table<A>(
        for country: Country, ipv6: Bool, parse: (String) throws -> CIDRTable<A>
    ) async throws -> CIDRTable<A> {
        // IPdeny asks for 0.5 to 1 second between requests.
        try await Task.sleep(for: pause)
        guard let text = try await fetch(Self.url(for: country, ipv6: ipv6)) else {
            if ipv6 && country.mayLackIPv6 { return CIDRTable() }
            throw Failure("the list was not found")
        }
        return try parse(text)
    }

    public static let download: Fetch = { url in
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 30
        configuration.httpCookieStorage = nil
        configuration.tlsMinimumSupportedProtocolVersion = .TLSv12
        configuration.httpAdditionalHeaders = ["User-Agent": "Ruzzhound"]
        let session = URLSession(configuration: configuration, delegate: NoRedirects(), delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(from: url)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 404 { return nil }
        guard status == 200 else { throw Failure("the server answered with status \(status)") }
        guard data.count <= maxFileSize, let text = String(data: data, encoding: .utf8) else {
            throw Failure("the server sent an unreadable file")
        }
        return text
    }

    private final class NoRedirects: NSObject, URLSessionTaskDelegate {
        func urlSession(
            _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
            newRequest request: URLRequest
        ) async -> URLRequest? { nil }
    }
}
