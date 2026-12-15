import AppKit
import Sparkle

/// App updates from GitHub releases. Both the list of versions and the download must carry Ruzzhound's signature.
/// The new app replaces the filter at its next start, see AppModel.updateExtensionIfNeeded().
@MainActor
final class AppUpdater {
    static let shared = AppUpdater()
    private let controller = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: nil, userDriverDelegate: nil)

    func start() {
        #if !DEBUG
        controller.startUpdater()
        #endif
    }

    func checkNow() {
        NSApp.activate(ignoringOtherApps: true)
        controller.checkForUpdates(nil)
    }
}
