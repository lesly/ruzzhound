import RuzzhoundCore
import SwiftUI

@main
struct RuzzhoundApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        // The app lives in `MenuBarItem`. SwiftUI wants a scene, and this one also gives the app its usual menus.
        Settings { EmptyView() }
            .commands {
                CommandGroup(replacing: .appSettings) {
                    Button("Settings…") { WindowPresenter.shared.show(.settings, model: delegate.model) }
                        .keyboardShortcut(",")
                }
            }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()

    func applicationDidFinishLaunching(_ notification: Notification) {
        MenuBarItem.shared.install(model: model)
        // A warning is about the protection, so it opens the menu with the switch. The others are about one app.
        BannerPresenter.shared.onClick = { [model] banner in
            if banner.staysOpen { MenuBarItem.shared.open() } else { WindowPresenter.shared.show(.log, model: model) }
        }
        #if DEBUG
        if DebugCommands.runIfAsked(model: model) { return }
        #endif
        if model.isInApplicationsFolder { AppUpdater.shared.start() }
        Task {
            await model.start()
            if model.needsSetup || !model.isInApplicationsFolder { WindowPresenter.shared.show(.setup, model: model) }
            if model.isInApplicationsFolder, model.needsSetup { SelfInstaller.ejectDownload() }
        }
    }
}
