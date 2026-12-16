import AppKit
import RuzzhoundCore
import Security

/// Looks through the installed apps for Russian makers and Russian tracking code, and for the certificate with which the
/// Russian state can pose as any website. Reads files on this Mac only. Nothing is sent and nothing is changed.
enum MacCheck {
    struct Finding: Identifiable, Sendable {
        let file: URL
        let reasons: [String]
        var id: URL { file }
        var name: String { file.deletingPathExtension().lastPathComponent }
    }

    struct Result: Sendable {
        var findings: [Finding] = []
        var certificates: [String] = []
        var checked = 0
    }

    /// Text that the code of a tracker always contains.
    private static let trackers: [(name: String, marks: [String])] = [
        ("AppMetrica, statistics by Yandex", ["appmetrica.yandex", "YandexMobileMetrica", "AppMetricaCore"]),
        ("Metrica, statistics by Yandex", ["mc.yandex.ru", "mc.yandex.com", "mc.webvisor."]),
        ("Yandex Ads", ["YandexMobileAds", "yandexadexchange.net"]),
        ("MyTracker, statistics by VK", ["tracker-api.my.com", "tracker-api.vk-analytics", "MyTrackerSDK"]),
        ("Jivo, a chat by Sber", ["code.jivosite.com"]),
    ]
    /// Every mark above contains one of these.
    private static let hints = ["andex", "AppMetricaCore", "webvisor", "racker-api", "MyTrackerSDK", "jivosite"]
    /// How the name in a maker's certificate starts, in small letters.
    private static let makers = ["kaspersky", "yandex", "yango", "doctor web", "mail.ru", "vkontakte", "v kontakte", "sberbank", "1c-", "1c "]
    /// For apps from the Mac App Store. Not "ru.": Telegram's identifier starts with that, and Telegram is not Russian.
    private static let identifiers = ["com.yandex.", "ru.yandex.", "com.kaspersky.", "com.drweb.", "com.vk.", "ru.mail."]
    private static let largestFile = 600_000_000

    static func run(progress: @escaping @Sendable (String) async -> Void) async -> Result {
        var result = Result(certificates: stateCertificates())
        var waiting = apps()[...]
        await withTaskGroup(of: Finding.self) { group in
            // Four at a time: much faster than one by one, and the Mac stays usable.
            func next() async {
                guard !Task.isCancelled, let app = waiting.popFirst() else { return }
                await progress(app.deletingPathExtension().lastPathComponent)
                group.addTask(priority: .utility) { Finding(file: app, reasons: reasons(for: app)) }
            }
            for _ in 0..<4 { await next() }
            while let finding = await group.next() {
                result.checked += 1
                if !finding.reasons.isEmpty { result.findings.append(finding) }
                await next()
            }
        }
        result.findings.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        return result
    }

    /// Everything in the two Applications folders, one folder deep, without Apple's apps and Ruzzhound itself.
    private static func apps() -> [URL] {
        let files = FileManager.default
        func contents(_ folder: URL) -> [URL] {
            (try? files.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey], options: .skipsHiddenFiles)) ?? []
        }
        let folders = [URL(fileURLWithPath: "/Applications"), files.homeDirectoryForCurrentUser.appendingPathComponent("Applications")]
        let items = folders.flatMap(contents).flatMap { $0.pathExtension == "app" ? [$0] : contents($0) }
        return items.filter { item in
            guard item.pathExtension == "app", let identifier = Bundle(url: item)?.bundleIdentifier else { return false }
            return !identifier.hasPrefix("com.apple.") && identifier != Identity.appID
        }
        .sorted { $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending }
    }

    private static func reasons(for app: URL) -> [String] {
        var reasons: [String] = []
        let identifier = Bundle(url: app)?.bundleIdentifier ?? ""
        if let maker = maker(of: app), makers.contains(where: maker.lowercased().hasPrefix) {
            reasons.append("Made by \(maker)")
        } else if identifiers.contains(where: identifier.lowercased().hasPrefix) {
            reasons.append("Its identifier, \(identifier), is one of a Russian maker")
        }
        var found = Set<String>()
        let files = FileManager.default.enumerator(at: app, includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey])
        while let file = files?.nextObject() as? URL, found.count < trackers.count, !Task.isCancelled {
            guard let facts = try? file.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]), facts.isRegularFile == true,
                  let size = facts.fileSize, (4_096...largestFile).contains(size),
                  ["", "dylib", "asar", "js"].contains(file.pathExtension),
                  let data = try? Data(contentsOf: file, options: .alwaysMapped)
            else { continue }
            // Most files have none of these, and then the longer marks need no look.
            guard hints.contains(where: { contains(data, $0) }) else { continue }
            for tracker in trackers where !found.contains(tracker.name) && tracker.marks.contains(where: { contains(data, $0) }) {
                found.insert(tracker.name)
            }
        }
        return reasons + trackers.map(\.name).filter(found.contains).map { "Contains \($0)" }
    }

    private static func contains(_ data: Data, _ text: String) -> Bool {
        data.withUnsafeBytes { bytes in
            guard let start = bytes.baseAddress else { return false }
            return memmem(start, bytes.count, text, text.utf8.count) != nil
        }
    }

    /// The name in the certificate. Apple signs the apps in its store itself, so those have none.
    private static func maker(of app: URL) -> String? {
        var code: SecStaticCode?
        var details: CFDictionary?
        var name: CFString?
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code,
              SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &details) == errSecSuccess,
              let leaf = ((details as? [CFString: Any])?[kSecCodeInfoCertificates] as? [SecCertificate])?.first,
              SecCertificateCopyCommonName(leaf, &name) == errSecSuccess
        else { return nil }
        return (name as String?).flatMap(AppReport.developer(inCertificate:))
    }

    /// Russia's ministry for digital affairs asks people to trust its own certificate.
    private static func stateCertificates() -> [String] {
        let names = [SecTrustSettingsDomain.user, .admin].flatMap { domain -> [String] in
            var certificates: CFArray?
            guard SecTrustSettingsCopyCertificates(domain, &certificates) == errSecSuccess else { return [] }
            return ((certificates as? [SecCertificate]) ?? []).filter { isTrusted($0, domain) }
                .compactMap { SecCertificateCopySubjectSummary($0) as String? }
        }
        return Set(names.filter { $0.hasPrefix("Russian Trusted") }).sorted()
    }

    /// The list also holds certificates that someone set to "Never Trust". No settings at all means: trust always.
    private static func isTrusted(_ certificate: SecCertificate, _ domain: SecTrustSettingsDomain) -> Bool {
        var settings: CFArray?
        guard SecTrustSettingsCopyTrustSettings(certificate, domain, &settings) == errSecSuccess else { return false }
        guard let settings = settings as? [[String: Any]], !settings.isEmpty else { return true }
        return settings.contains { setting in
            guard let result = (setting[kSecTrustSettingsResult as String] as? NSNumber)?.uint32Value else { return true }
            return result == SecTrustSettingsResult.trustRoot.rawValue || result == SecTrustSettingsResult.trustAsRoot.rawValue
        }
    }
}
