import Foundation
import Testing
@testable import RuzzhoundCore

@Suite struct AppReportTests {
    private func report(
        app: String = "Weather Bar", bundle: String = "com.example.weather-bar", developer: String = "Example Ltd",
        team: String = "ABCDE12345"
    ) -> AppReport? {
        AppReport(app: app, bundle: bundle, developer: developer, team: team, country: .russia)
    }

    /// The whole message, so nothing can slip into it unnoticed.
    @Test func sendsOnlyPublicFacts() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        #expect(String(decoding: try encoder.encode(try #require(report())), as: UTF8.self) ==
            #"{"app":"Weather Bar","bundle":"com.example.weather-bar","country":"RU","developer":"Example Ltd","team":"ABCDE12345"}"#)
    }

    @Test func refusesWhatTheServerRefuses() {
        #expect(report(app: "") == nil && report(app: String(repeating: "x", count: 81)) == nil)
        #expect(report(app: "a\nb") == nil && report(app: "a\u{202E}b") == nil && report(developer: "<b>") == nil)
        #expect(report(bundle: "../etc") == nil && report(bundle: "a b.c") == nil && report(bundle: "ab") == nil)
        #expect(report(team: "abcde12345") == nil && report(team: "SHORT") == nil)
        #expect(report(developer: AppReport.storeDeveloper) != nil)
        #expect(report(app: "Погода & Co.", developer: "Приклад, ТОВ") != nil)
    }

    @Test func readsTheDeveloper() {
        #expect(AppReport.developer(inCertificate: "Developer ID Application: Example Ltd (ABCDE12345)") == "Example Ltd")
        #expect(AppReport.developer(inCertificate: "Developer ID Application: Example (EU) Ltd (ABCDE12345)") == "Example (EU) Ltd")
        #expect(AppReport.developer(inCertificate: "Apple Mac OS Application Signing") == nil)
    }
}
