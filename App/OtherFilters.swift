import AppKit

/// Another running app that can stop connections, such as a firewall or an ad blocker. If it stops our self test first,
/// the test never reaches Ruzzhound.
struct OtherFilter: Identifiable, Equatable {
    let name: String
    let icon: NSImage
    var id: String { name }

    /// Looks inside running apps for a network extension that filters or redirects connections. Plain VPNs do not count.
    @MainActor
    static func running() -> [OtherFilter] {
        var found: [OtherFilter] = []
        for app in NSWorkspace.shared.runningApplications where app != .current {
            guard let url = app.bundleURL, url.pathExtension == "app", filtersConnections(url) else { continue }
            let name = app.localizedName ?? url.deletingPathExtension().lastPathComponent
            if !found.contains(where: { $0.name == name }) {
                found.append(OtherFilter(name: name, icon: NSWorkspace.shared.icon(forFile: url.path)))
            }
        }
        return found
    }

    private static func filtersConnections(_ app: URL) -> Bool {
        let folder = app.appendingPathComponent("Contents/Library/SystemExtensions")
        let extensions = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return extensions.contains { url in
            let info = NSDictionary(contentsOf: url.appendingPathComponent("Contents/Info.plist"))
            let network = info?["NetworkExtension"] as? [String: Any]
            let kinds = (network?["NEProviderClasses"] as? [String: Any])?.keys ?? [:].keys
            return kinds.contains { $0.hasSuffix(".filter-data") || $0.hasSuffix(".filter-packet") || $0.hasSuffix(".app-proxy") }
        }
    }
}
