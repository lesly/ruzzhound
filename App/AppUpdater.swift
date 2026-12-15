import AppKit
import Sparkle

/// App updates from GitHub releases. Both the list of versions and the download must carry Ruzzhound's signature.
/// The new app replaces the filter at its next start, see AppModel.updateExtensionIfNeeded().
@MainActor
final class AppUpdater: NSObject, ObservableObject, SPUUpdaterDelegate {
    static let shared = AppUpdater()
    private lazy var controller = SPUStandardUpdaterController(
        startingUpdater: false, updaterDelegate: self, userDriverDelegate: nil)
    private var waiting: Task<Void, Never>?

    /// Off by default. Sparkle keeps the choice, and its own update window has the same checkbox.
    var installsByItself: Bool {
        get { controller.updater.automaticallyDownloadsUpdates }
        set {
            objectWillChange.send()
            controller.updater.automaticallyDownloadsUpdates = newValue
        }
    }

    func start() {
        #if !DEBUG
        controller.startUpdater()
        #endif
    }

    func checkNow() {
        NSApp.activate(ignoringOtherApps: true)
        controller.checkForUpdates(nil)
    }

    /// Sparkle would wait until the app quits, and a menu bar app almost never does. So the update goes in as soon as no
    /// window of ours is open. The app starts again by itself, and the filter keeps running until the new one takes over.
    nonisolated func updater(
        _ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem, immediateInstallationBlock install: @escaping () -> Void
    ) -> Bool {
        MainActor.assumeIsolated {
            waiting?.cancel()
            waiting = Task {
                while !Task.isCancelled {
                    if installsByItself, !Self.isInUse { return install() }
                    try? await Task.sleep(for: .seconds(60))
                }
            }
        }
        return true
    }

    private static var isInUse: Bool {
        NSApp.windows.contains { $0.isVisible && !$0.className.contains("StatusBar") }
    }
}
