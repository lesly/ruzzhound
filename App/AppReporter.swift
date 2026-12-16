import AppKit
import RuzzhoundCore
import Security

/// Sends a report about one app, and only when someone clicks "Send report". See AppReport for what is in it.
enum AppReporter {
    struct NotPossible: LocalizedError {
        let errorDescription: String?
        init(_ reason: String) { errorDescription = reason }
    }

    static let listURL = URL(string: "https://lesly.github.io/ruzzhound/apps.html")!
    private static let address = URL(string: "https://ruzzhound.leslyg.com/report")!
    private static let reportedKey = "reportedApps"

    /// Only for events where the connection filter saw a real app, not a command line tool.
    static func canReport(_ event: BlockedEvent) -> Bool {
        event.kind == .connection && event.country != nil && event.appPath?.hasSuffix(".app") == true && event.appFile != nil
    }

    /// Reads who made the app from its signature, so a renamed app cannot pass for another one.
    static func report(for event: BlockedEvent) async throws -> AppReport {
        guard let file = event.appFile, let country = event.country else { throw NotPossible("This app is no longer on your Mac.") }
        // These open what the user picks, so a block says nothing about the app.
        for link in ["https://example.com", "mailto:someone@example.com"] {
            let openers = NSWorkspace.shared.urlsForApplications(toOpen: URL(string: link)!)
            if openers.contains(where: { $0.resolvingSymlinksInPath().path == file.resolvingSymlinksInPath().path }) {
                throw NotPossible("This app opens the sites and messages that you choose. A report would say nothing about the app itself.")
            }
        }
        return try await Task.detached { try signedReport(of: file, country: country) }.value
    }

    private static func signedReport(of file: URL, country: Country) throws -> AppReport {
        let unsigned = NotPossible("Ruzzhound cannot tell for sure who made this app, so it cannot be reported.")
        // Signed with a Developer ID, or by the Mac App Store.
        let rule = """
            anchor apple generic and (certificate leaf[field.1.2.840.113635.100.6.1.9] exists \
            or certificate 1[field.1.2.840.113635.100.6.2.6] exists and certificate leaf[field.1.2.840.113635.100.6.1.13] exists)
            """
        var code: SecStaticCode?
        var requirement: SecRequirement?
        var details: CFDictionary?
        guard SecStaticCodeCreateWithPath(file as CFURL, [], &code) == errSecSuccess, let code,
              SecRequirementCreateWithString(rule as CFString, [], &requirement) == errSecSuccess,
              SecStaticCodeCheckValidity(code, SecCSFlags(rawValue: kSecCSBasicValidateOnly), requirement) == errSecSuccess,
              SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &details) == errSecSuccess,
              let signed = details as? [CFString: Any], let bundle = signed[kSecCodeInfoIdentifier] as? String,
              let team = signed[kSecCodeInfoTeamIdentifier] as? String, let plist = signed[kSecCodeInfoPList] as? [String: Any],
              let name = (plist["CFBundleDisplayName"] ?? plist["CFBundleName"]) as? String
        else { throw unsigned }
        if bundle.hasPrefix("com.apple.") { throw NotPossible("This app is from Apple. Only apps from other makers can be reported.") }

        var certificateName: CFString?
        if let leaf = (signed[kSecCodeInfoCertificates] as? [SecCertificate])?.first { SecCertificateCopyCommonName(leaf, &certificateName) }
        // Apple signs the apps in its store itself, so there only the team number tells who made them.
        let developer = (certificateName as String?).flatMap(AppReport.developer(inCertificate:)) ?? AppReport.storeDeveloper
        guard let report = AppReport(app: name, bundle: bundle, developer: developer, team: team, country: country) else { throw unsigned }
        return report
    }

    static func send(_ report: AppReport) async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        configuration.httpCookieStorage = nil
        configuration.tlsMinimumSupportedProtocolVersion = .TLSv12
        // Without these, macOS adds its version and the user's languages.
        configuration.httpAdditionalHeaders = ["User-Agent": "Ruzzhound", "Accept-Language": "en"]
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        var request = URLRequest(url: address)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(report)
        let failure = NotPossible("The report could not be sent. Please try again later.")
        guard let (_, response) = try? await session.data(for: request), (response as? HTTPURLResponse)?.statusCode == 204 else {
            throw failure
        }
    }

    // MARK: One report for each app, remembered in this account on this Mac only

    /// By identifier, so it also holds when the app moves to another folder.
    static func wasReported(_ event: BlockedEvent) -> Bool {
        guard let reported = UserDefaults.standard.stringArray(forKey: reportedKey), let file = event.appFile,
              let bundle = Bundle(url: file)?.bundleIdentifier else { return false }
        return reported.contains(bundle)
    }

    static func markReported(_ report: AppReport) {
        let reported = UserDefaults.standard.stringArray(forKey: reportedKey) ?? []
        if !reported.contains(report.bundle) { UserDefaults.standard.set(reported + [report.bundle], forKey: reportedKey) }
    }
}
