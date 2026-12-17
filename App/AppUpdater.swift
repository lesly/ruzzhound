import AppKit
import Combine
import Sparkle

/// App updates from GitHub releases. Both the list of versions and the download must carry Ruzzhound's signature.
/// The new app replaces the filter at its next start, see AppModel.updateExtensionIfNeeded().
@MainActor
final class AppUpdater: NSObject, ObservableObject, SPUUpdaterDelegate {
    static let shared = AppUpdater()
    private lazy var controller = SPUStandardUpdaterController(
        startingUpdater: false, updaterDelegate: self, userDriverDelegate: nil)
    private var waiting: Task<Void, Never>?
    private var installNow: (() -> Void)?

    /// The newer version that the menu shows. Remembered, because Sparkle looks only once a day.
    @Published private(set) var available = AppUpdater.remembered
    /// Already on this Mac, so it only has to be put in place.
    @Published private(set) var isDownloaded = false
    /// False while Sparkle looks or downloads by itself. It ignores clicks then.
    @Published private(set) var canCheck = true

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
        controller.updater.publisher(for: \.canCheckForUpdates).receive(on: DispatchQueue.main).assign(to: &$canCheck)
        #endif
    }

    func checkNow() {
        NSApp.activate(ignoringOtherApps: true)
        controller.checkForUpdates(nil)
    }

    /// The button in the menu. Sparkle's window shows what is new first, unless the update is already downloaded.
    func update() {
        guard let install = installNow else { return checkNow() }
        waiting?.cancel()
        installNow = nil
        install()
    }

    private static var remembered: String? {
        let saved = UserDefaults.standard
        guard let build = saved.string(forKey: "availableBuild").flatMap(Int.init),
              let installed = (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String).flatMap(Int.init),
              build > installed else { return nil }
        return saved.string(forKey: "availableVersion")
    }

    private func remember(_ version: String?, build: String? = nil) {
        available = version
        UserDefaults.standard.set(version, forKey: "availableVersion")
        UserDefaults.standard.set(build, forKey: "availableBuild")
    }

    nonisolated func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        let version = item.displayVersionString, build = item.versionString
        MainActor.assumeIsolated { remember(version, build: build) }
    }

    nonisolated func updaterDidNotFindUpdate(_ updater: SPUUpdater) {
        MainActor.assumeIsolated { remember(nil) }
    }

    nonisolated func updater(
        _ updater: SPUUpdater, userDidMake choice: SPUUserUpdateChoice, forUpdate item: SUAppcastItem, state: SPUUserUpdateState
    ) {
        if choice == .skip { MainActor.assumeIsolated { remember(nil) } }
    }

    #if DEBUG
    /// For the pictures only.
    func show(sample version: String?, isDownloaded: Bool = false, canCheck: Bool = true) {
        (available, self.isDownloaded, self.canCheck) = (version, isDownloaded, canCheck)
    }
    #endif

    /// Sparkle would wait until the app quits, and a menu bar app almost never does. So the update goes in as soon as no
    /// window of ours is open. The app starts again by itself, and the filter keeps running until the new one takes over.
    nonisolated func updater(
        _ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem, immediateInstallationBlock install: @escaping () -> Void
    ) -> Bool {
        MainActor.assumeIsolated {
            waiting?.cancel()
            installNow = install
            isDownloaded = true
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
