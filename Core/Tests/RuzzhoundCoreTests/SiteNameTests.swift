import Testing
@testable import RuzzhoundCore

@Suite struct SiteNameTests {
    @Test(arguments: [
        ("ads.example.ru", Country.russia), ("EXAMPLE.RU.", .russia), ("example.su", .russia),
        ("xn--e1afmkfd.xn--p1ai", .russia), ("mc.yandex.net", .russia), ("vk.com", .russia),
        ("example.by", .belarus), ("example.ir", .iran), ("example.kp", .northKorea), ("www.presstv.com", .iran),
    ])
    func findsTheCountry(_ name: String, _ country: Country) {
        #expect(SiteNames.country(of: name) == country)
    }

    /// Only whole parts of a name count, and only at its end.
    @Test(arguments: [
        "ru", "", ".", "ru.example.com", "guru", "notvk.com", "vk.com.example.org", "yandex.ua", "rada.gov.ua",
        "example.com.ua", "printer.local", "apple.com",
    ])
    func leavesOthersAlone(_ name: String) {
        #expect(SiteNames.country(of: name) == nil)
    }

    @Test func followsTheChoice() {
        #expect(Policy().country(ofSite: "example.ru") == .russia)
        #expect(Policy().country(ofSite: "example.ir") == nil)
        for (name, country) in [("example.by", Country.belarus), ("example.ir", .iran), ("example.kp", .northKorea)] {
            #expect(Policy(countries: [country]).country(ofSite: name) == country)
        }
        #expect(Policy(usesSiteNames: false).country(ofSite: "example.ru") == nil)
    }
}
