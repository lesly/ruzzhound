import AppKit

/// macOS only allows network filters from the Applications folder. Instead of explaining that, Ruzzhound moves itself.
@MainActor
enum SelfInstaller {
    private static let destination = URL(fileURLWithPath: "/Applications/Ruzzhound.app")

    struct Failed: LocalizedError {
        var errorDescription: String? { "Ruzzhound could not move itself. Please drag it into your Applications folder." }
    }

    /// Copies this app into Applications, opens the copy and quits. An older copy goes to the Trash.
    static func moveToApplications() async throws {
        let files = FileManager.default
        do {
            for old in NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
            where old != .current { old.terminate() }
            // Copied next to its final place first, so an interrupted copy never looks like the app.
            let temporary = destination.deletingLastPathComponent().appendingPathComponent(".Ruzzhound-\(UUID().uuidString).app")
            defer { try? files.removeItem(at: temporary) }
            try files.copyItem(at: Bundle.main.bundleURL, to: temporary)
            trustCopy(temporary)
            if files.fileExists(atPath: destination.path) { try files.trashItem(at: destination, resultingItemURL: nil) }
            try files.moveItem(at: temporary, to: destination)

            let configuration = NSWorkspace.OpenConfiguration()
            configuration.createsNewApplicationInstance = true
            _ = try await NSWorkspace.shared.openApplication(at: destination, configuration: configuration)
        } catch {
            throw Failed()
        }
        NSApp.terminate(nil)
    }

    /// The user has just answered macOS's question about opening this download. Without this, the same question would
    /// come up again for the copy. The signature and Apple's notarization stay in place and are still checked.
    private static func trustCopy(_ app: URL) {
        let contents = FileManager.default.enumerator(at: app, includingPropertiesForKeys: nil)?.compactMap { $0 as? URL } ?? []
        for url in [app] + contents { removexattr(url.path, "com.apple.quarantine", XATTR_NOFOLLOW) }
    }

    /// The opened download is not needed any more.
    static func ejectDownload() {
        let volume = URL(fileURLWithPath: "/Volumes/Ruzzhound")
        guard FileManager.default.fileExists(atPath: volume.appendingPathComponent("Ruzzhound.app").path) else { return }
        try? NSWorkspace.shared.unmountAndEjectDevice(at: volume)
    }
}
