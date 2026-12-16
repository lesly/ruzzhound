import Foundation
import Testing
@testable import RuzzhoundCore

@Suite struct ZoneFileTests {
    @Test func acceptsCleanLists() throws {
        #expect(try ZoneFile.parseIPv4("5.8.0.0/22\n2.56.24.0/22\n").blocks.count == 2)
        #expect(try ZoneFile.parseIPv4("5.8.0.0/22\r\n2.56.24.0/22\r\n").blocks.count == 2)
        #expect(try ZoneFile.parseIPv6("2001:0640:0000:0000:0000:0000:0000:0000/32").blocks.count == 1)
    }

    @Test func rejectsEmptyAndMalformed() {
        #expect(throws: ZoneFile.Problem.empty) { try ZoneFile.parseIPv4("") }
        #expect(throws: ZoneFile.Problem.empty) { try ZoneFile.parseIPv4("\n\n") }
        #expect(throws: ZoneFile.Problem.malformed(line: 2)) { try ZoneFile.parseIPv4("5.8.0.0/22\n<html>\n") }
        #expect(throws: ZoneFile.Problem.malformed(line: 1)) { try ZoneFile.parseIPv6("5.8.0.0/22") }
    }

    @Test(arguments: ["0.0.0.0/0", "0.0.0.0/8", "10.0.0.0/8", "192.168.1.0/24", "127.0.0.0/8", "100.64.0.0/10", "224.0.0.0/8", "17.0.0.0/8", "8.0.0.0/7"])
    func rejectsDangerousIPv4(_ range: String) {
        #expect(throws: ZoneFile.Problem.dangerous(range)) { try ZoneFile.parseIPv4("5.8.0.0/22\n\(range)") }
    }

    @Test(arguments: ["::/0", "fe80::/16", "fc00::/16", "ff00::/16", "2000::/3", "2001:db8::/32"])
    func rejectsDangerousIPv6(_ range: String) {
        #expect(throws: ZoneFile.Problem.dangerous(range)) { try ZoneFile.parseIPv6(range) }
    }

    @Test func rejectsListThatCoversTooMuch() {
        let many = (20..<40).map { "\($0).0.0.0/8" }.joined(separator: "\n")
        #expect(throws: ZoneFile.Problem.coversTooMuch) { try ZoneFile.parseIPv4(many) }
    }
}

@Suite struct DatabaseTests {
    private func temporaryFile() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("ruzzhound-test-\(UUID()).db")
    }

    @Test func builtInListsAreValid() throws {
        let database = try BuiltInLists.load()
        #expect(Set(database.ranges.keys) == Set(Country.allCases))
        #expect(database.ranges[.russia]!.v4.blocks.count > 5000)
        #expect(database.ranges[.northKorea]!.v6.blocks.isEmpty)
    }

    @Test func survivesSaveAndLoad() throws {
        let url = temporaryFile()
        defer { try? FileManager.default.removeItem(at: url) }
        let database = try BuiltInLists.load()
        try database.write(to: url)
        #expect(try CountryDatabase(contentsOf: url) == database)
    }

    @Test func rejectsTruncatedOrEditedFile() throws {
        let text = try BuiltInLists.load().serialized()
        for size in [0, 10, 5_000, text.utf8.count - 2] {
            #expect(throws: (any Error).self) { try CountryDatabase(serialized: String(text.prefix(size))) }
        }
        #expect(throws: (any Error).self) {
            try CountryDatabase(serialized: text.replacingOccurrences(of: "[RU 4]\n", with: "[RU 4]\n0.0.0.0/0\n"))
        }
    }

    /// DB-IP knows Russian hosts in blocks that are registered elsewhere.
    @Test func secondListOnlyAdds() throws {
        let main = try BuiltInLists.load(), extra = try BuiltInLists.loadExtra()
        let before = Matcher(database: main, enabled: [.russia]), after = Matcher(database: main, extra: extra, enabled: [.russia])
        let more = extra.ranges[.russia]!.v4.blocks.filter { before.country(of: .v4($0.base)) == nil }
        #expect(more.count > 1000)
        #expect(more.allSatisfy { after.country(of: .v4($0.base)) == .russia })
        #expect(main.ranges[.russia]!.v4.blocks.allSatisfy { after.country(of: .v4($0.base)) == .russia })
        #expect(Matcher(database: main, extra: extra, enabled: [.belarus]).country(of: .v4(more[0].base)) != .russia)
    }

    @Test func matcherFollowsSelectedCountries() throws {
        let database = try BuiltInLists.load()
        let yandex = IPAddress("77.88.8.8")!, yandex6 = IPAddress("2a02:6b8::feed:0ff")!, belarus = IPAddress("178.124.129.12")!
        let both = Matcher(database: database, enabled: Country.enabledByDefault)
        #expect(both.country(of: yandex) == .russia)
        #expect(both.country(of: yandex6) == .russia)
        #expect(both.country(of: IPAddress("::ffff:77.88.8.8")!) == .russia)
        #expect(both.country(of: belarus) == .belarus)
        #expect(both.country(of: IPAddress("175.45.176.1")!) == nil)

        let onlyBelarus = Matcher(database: database, enabled: [.belarus])
        #expect(onlyBelarus.country(of: yandex) == nil)
        #expect(onlyBelarus.country(of: belarus) == .belarus)
        #expect(Matcher(database: database, enabled: []).country(of: belarus) == nil)
    }

    /// Ukraine is never a target. 91.198.36.14 is rada.gov.ua's network, 195.230.131.1 is in Ukraine's list too.
    @Test func leavesUkraineAndEverydayServicesAlone() throws {
        let matcher = Matcher(
            database: try BuiltInLists.load(), extra: try BuiltInLists.loadExtra(), enabled: Set(Country.allCases))
        for address in ["195.230.131.1", "1.1.1.1", "8.8.8.8", "17.253.144.10", "192.168.1.1", "127.0.0.1", "100.100.100.100", "224.0.0.251", "2606:4700:4700::1111", "fe80::1", "::1", "ff02::fb"] {
            #expect(matcher.country(of: IPAddress(address)!) == nil, "\(address)")
        }
    }
}

@Suite struct UpdaterTests {
    private let current = try! BuiltInLists.load()

    private func updater(_ change: @escaping @Sendable (Country, Bool, String?) throws -> String?) -> DatabaseUpdater {
        let base = current
        return DatabaseUpdater(pause: .zero) { url in
            for country in Country.allCases {
                for ipv6 in [false, true] where DatabaseUpdater.url(for: country, ipv6: ipv6) == url {
                    let ranges = base.ranges[country]!
                    let lines = ipv6 ? ranges.v6.blocks.map(\.description) : ranges.v4.blocks.map(\.description)
                    return try change(country, ipv6, lines.isEmpty ? nil : lines.joined(separator: "\n"))
                }
            }
            return nil
        }
    }

    @Test func buildsNewDatabase() async throws {
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        let new = try await updater { _, _, text in text }.update(from: current, needed: Set(Country.allCases), now: now)
        #expect(new.database.updated == now)
        #expect(new.database.ranges == current.ranges)
        #expect(new.problem == nil)
    }

    /// A country with a bad download keeps its old list, and the others still get their new one.
    @Test func aBadDownloadOnlyHoldsBackItsCountry() async throws {
        let cases: [(Country, @Sendable (Bool, String?) throws -> String?)] = [
            (.iran, { ipv6, text in ipv6 ? nil : text }),                     // missing
            (.belarus, { ipv6, text in ipv6 ? text : "" }),                   // empty
            (.russia, { ipv6, text in ipv6 ? text : "<html>error</html>" }),  // not a list
            (.russia, { ipv6, text in ipv6 ? text : "5.8.0.0/22" }),          // lost most ranges
            (.northKorea, { _, _ in throw URLError(.networkConnectionLost) }), (.russia, { _, _ in throw URLError(.timedOut) }),
        ]
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        // A range that only the new lists have.
        let added: [Country: String] = [.russia: "5.5.5.0/24", .belarus: "5.5.6.0/24", .iran: "5.5.7.0/24", .northKorea: "5.5.8.0/24"]
        for (broken, change) in cases {
            let updater = updater { country, ipv6, text in
                if country == broken { return try change(ipv6, text) }
                return ipv6 ? text : text! + "\n" + added[country]!
            }
            let new = try await updater.update(from: current, needed: [broken], now: now)
            #expect(new.database.ranges[broken] == current.ranges[broken])
            #expect(new.problem?.hasPrefix(broken.name) == true)
            #expect(new.database.updated == current.updated, "the warning about old lists must still come")
            for country in Country.allCases where country != broken {
                #expect(new.database.ranges[country]!.v4.contains(IPv4(added[country]!.replacingOccurrences(of: "0/24", with: "1"))!))
            }
            let others = Set(Country.allCases).subtracting([broken])
            #expect(try await updater.update(from: current, needed: others, now: now).database.updated == now)
        }
        // Without an old list to keep, every country has to arrive.
        await #expect(throws: DatabaseUpdater.Failure.self) {
            try await updater { country, _, text in country == .iran ? nil : text }.update(from: nil, needed: [.russia])
        }
        await #expect(throws: DatabaseUpdater.Failure.self) {
            try await updater { _, _, _ in throw URLError(.notConnectedToInternet) }.update(from: current, needed: [.russia])
        }
    }

    @Test func updatesTheSecondList() async throws {
        let old = try BuiltInLists.loadExtra()
        func update(_ text: String?) async throws -> CountryDatabase {
            try await DatabaseUpdater(pause: .zero) { $0 == DatabaseUpdater.extraURL ? text : nil }.updateExtra(from: old)
        }
        #expect(try await update(old.serialized()) == old)
        var gutted = old
        gutted.ranges[.russia]!.v4 = CIDRTable([CIDR("5.8.0.0/22")!])
        let dangerous = old.serialized().replacingOccurrences(of: "[RU 4]\n", with: "[RU 4]\n17.0.0.0/8\n")
        for text in [nil, "", "<html>error</html>", String(old.serialized().dropLast(10)), gutted.serialized(), dangerous] {
            await #expect(throws: DatabaseUpdater.Failure.self) { try await update(text) }
        }
    }

    @Test func builtInURLs() {
        #expect(DatabaseUpdater.url(for: .russia, ipv6: false).absoluteString == "https://www.ipdeny.com/ipblocks/data/aggregated/ru-aggregated.zone")
        #expect(DatabaseUpdater.url(for: .belarus, ipv6: true).absoluteString == "https://www.ipdeny.com/ipv6/ipaddresses/aggregated/by-aggregated.zone")
    }
}
