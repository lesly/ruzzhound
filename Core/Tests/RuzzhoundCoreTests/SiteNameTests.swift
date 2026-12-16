import Foundation
import Testing
@testable import RuzzhoundCore

@Suite struct SiteNameTests {
    private let names = try! BuiltInLists.loadSites()

    @Test(arguments: [
        ("ads.example.ru", Country.russia), ("EXAMPLE.RU.", .russia), ("example.su", .russia),
        ("xn--e1afmkfd.xn--p1ai", .russia), ("mc.yandex.net", .russia), ("vk.com", .russia), ("ads.yandex", .russia),
        ("mc.yandex.com.tr", .russia), ("mc.webvisor.org", .russia), ("www.kaspersky.co.uk", .russia), ("rt.com", .russia),
        ("example.by", .belarus), ("example.ir", .iran), ("example.kp", .northKorea), ("www.presstv.com", .iran),
    ])
    func findsTheCountry(_ name: String, _ country: Country) {
        #expect(names.country(of: name) == country)
    }

    /// Only whole parts of a name count, and only at its end.
    @Test(arguments: [
        "ru", "", ".", "ru.example.com", "guru", "notvk.com", "vk.com.example.org", "yandex.ua", "rada.gov.ua",
        "example.com.ua", "printer.local", "apple.com", "example.com.tr", "com.tr", "example.co.uk", "start.com", "support.apple.com", "customer.twc1.net", "customer.beget.tech", "www.x5.com",
    ])
    func leavesOthersAlone(_ name: String) {
        #expect(names.country(of: name) == nil)
    }

    @Test func followsTheChoice() {
        #expect(Policy().country(ofSite: "example.ru", in: names) == .russia)
        #expect(Policy().country(ofSite: "example.ir", in: names) == nil)
        for (name, country) in [("example.by", Country.belarus), ("example.ir", .iran), ("example.kp", .northKorea)] {
            #expect(Policy(countries: [country]).country(ofSite: name, in: names) == country)
        }
        #expect(Policy(usesSiteNames: false).country(ofSite: "example.ru", in: names) == nil)
    }

    // MARK: The list itself

    private func list(_ sites: String) -> String { "ruzzhound-sites 1 1797418800\n# a note\n[RU]\nexample.com\n\(sites)\nend\n" }

    @Test func readsAList() throws {
        let list = try SiteNames(text: list("[BY]\nexample.org"))
        #expect(list.count == 2)
        #expect(list.updated == Date(timeIntervalSince1970: 1_797_418_800))
        #expect(list.country(of: "a.b.example.org") == .belarus)
    }

    @Test(arguments: [
        "com", "com.tr", "co.uk", "apple.com", "cdn.apple.com", "telegram.org", "yandex.ua", "example.com.ua", "Example.com", "exa mple.com",
        "example..com", "-example.com", "https://example.com", "<html>", "[XX]", "1.2.3.4/8",
    ])
    func refusesABadLine(_ line: String) {
        #expect(throws: SiteNames.Refused.self) { try SiteNames(text: list(line)) }
    }

    @Test func refusesABrokenFile() throws {
        for text in ["", "<html>error</html>", "ruzzhound-sites 1 1\nend", "ruzzhound-sites 1 1\n[BY]\nexample.com\nend",
                     String(list("").dropLast(4)), "ruzzhound-sites 1 1\nexample.com\nend"] {
            #expect(throws: SiteNames.Refused.self) { try SiteNames(text: text) }
        }
        #expect(throws: SiteNames.Refused.self) { try SiteNames(text: list("")).checkShrink(from: names) }
        try names.checkShrink(from: names)
        try names.checkShrink(from: nil)
    }

    @Test func updates() async throws {
        func update(_ text: String?) async throws -> SiteNames {
            try await DatabaseUpdater(pause: .zero) { $0 == DatabaseUpdater.sitesURL ? text : nil }
                .updateSites(from: SiteNames(text: list("a.com\nb.com"))).names
        }
        #expect(try await update(list("a.com\nb.com\nc.com")).count == 4)
        for text in [nil, "", list("").replacingOccurrences(of: "end\n", with: ""), list("")] {
            await #expect(throws: DatabaseUpdater.Failure.self) { try await update(text) }
        }
    }
}

@Suite struct BlockedAppTests {
    @Test func survivesSaveAndLoad() throws {
        var policy = Policy()
        policy.setBlocked(BlockedApp(key: "ABCDE12345 com.example.app", name: "Example"), true)
        #expect(policy.blocks(appWithKey: "ABCDE12345 com.example.app"))
        #expect(!policy.blocks(appWithKey: "ABCDE12345 com.example.other"))
        #expect(try JSONDecoder().decode(Policy.self, from: JSONEncoder().encode(policy)) == policy)
        policy.setBlocked(BlockedApp(key: "ABCDE12345 com.example.app", name: "New name"), false)
        #expect(policy == Policy())
    }

    @Test func readsChoicesFromBefore() throws {
        let old = try JSONDecoder().decode(Policy.self, from: Data(#"{"countries":["RU"],"usesSiteNames":true,"unblocked":[]}"#.utf8))
        #expect(old.blockedApps.isEmpty)
    }

    @Test func leavesMacOSAlone() {
        #expect(BlockedApp(path: "/System/Applications/Calculator.app") == nil)
        #expect(BlockedApp(path: "/usr/bin/curl") == nil)
        #expect(BlockedApp(path: "/nowhere/Example.app") == BlockedApp(key: "/nowhere/Example.app", name: "Example"))
    }
}
