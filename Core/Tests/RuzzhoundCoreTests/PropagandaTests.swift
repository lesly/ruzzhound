import Foundation
import Testing
@testable import RuzzhoundCore

@Suite struct PropagandaTests {
    private let sites = try! BuiltInLists.loadPropaganda()

    @Test func findsTheNetwork() {
        #expect(sites.count > 100)
        for name in ["news-pravda.com", "France.News-Pravda.com.", "pravda-fr.com"] { #expect(sites.network(of: name) == "Pravda network") }
        #expect(sites.network(of: "www.rt.com") == "Outlet banned in the EU")
    }

    /// Real newspapers with a similar name, and names that only end alike.
    @Test(arguments: [
        "", "com", "pravda.com.ua", "www.pravda.com.ua", "pravda.sk", "mynews-pravda.com", "news-pravda.com.example.org", "start.com",
        "www.unian.ua", "lemonde.fr", "www.spiegel.de", "ruzzhound.com",
    ])
    func leavesOthersAlone(_ name: String) {
        #expect(sites.network(of: name) == nil)
    }

    @Test func isOffUntilTheUserTurnsItOn() throws {
        #expect(Policy().network(ofSite: "news-pravda.com", in: sites) == nil)
        // Without any country and without the other site names too.
        let policy = Policy(countries: [], usesSiteNames: false, blocksPropaganda: true)
        #expect(policy.network(ofSite: "news-pravda.com", in: sites) == "Pravda network")
        #expect(try JSONDecoder().decode(Policy.self, from: JSONEncoder().encode(policy)) == policy)
        let old = try JSONDecoder().decode(Policy.self, from: Data(#"{"countries":["RU"],"usesSiteNames":true,"unblocked":[]}"#.utf8))
        #expect(!old.blocksPropaganda)
    }

    private func list(_ lines: String) -> String { "ruzzhound-propaganda 1 1797418800\n# a source\n[Some network]\nexample.com\n\(lines)\nend\n" }

    @Test func readsAList() throws {
        let list = try PropagandaSites(text: list("[Another 2]\nexample.org"))
        #expect(list.count == 2)
        #expect(list.updated == Date(timeIntervalSince1970: 1_797_418_800))
        #expect(list.network(of: "a.example.org") == "Another 2")
    }

    @Test(arguments: ["com", "co.uk", "apple.com", "pravda.com.ua", "Example.com", "<html>", "[]", "[<b>]", "https://example.com"])
    func refusesABadLine(_ line: String) {
        #expect(throws: SiteNames.Refused.self) { try PropagandaSites(text: list(line)) }
    }

    @Test func refusesABrokenFile() throws {
        for text in ["", "ruzzhound-propaganda 1 1\nend", "ruzzhound-sites 1 1\n[A]\nexample.com\nend", String(list("").dropLast(4))] {
            #expect(throws: SiteNames.Refused.self) { try PropagandaSites(text: text) }
        }
        #expect(throws: SiteNames.Refused.self) { try PropagandaSites(text: list("")).checkShrink(from: sites) }
        try sites.checkShrink(from: sites)
    }

    @Test func updates() async throws {
        func update(_ text: String?) async throws -> PropagandaSites {
            try await DatabaseUpdater(pause: .zero) { $0 == DatabaseUpdater.propagandaURL ? text : nil }
                .updatePropaganda(from: PropagandaSites(text: list("a.com\nb.com"))).sites
        }
        #expect(try await update(list("a.com\nb.com\nc.com")).count == 4)
        for text in [nil, "", list("")] { await #expect(throws: DatabaseUpdater.Failure.self) { try await update(text) } }
    }

    @Test func showsInTheLog() throws {
        let event = BlockedEvent(kind: .connection, host: "news-pravda.com", address: "192.0.2.1", country: nil, network: "Pravda network", transport: 6, isByName: true)
        #expect(event.countryLabel == "Pravda network")
        #expect(!event.isAppBlock)
        #expect(BlockedEvent(kind: .connection, address: "192.0.2.1", country: nil, transport: 6).isAppBlock)
        #expect(try JSONDecoder().decode(BlockedEvent.self, from: JSONEncoder().encode(event)) == event)
    }
}
