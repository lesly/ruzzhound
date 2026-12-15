import RuzzhoundCore
import SwiftUI
import UserNotifications

@main
struct RuzzhoundApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        MenuBarExtra {
            PopoverView().environmentObject(delegate.model)
        } label: {
            MenuBarIcon(model: delegate.model)
        }
        .menuBarExtraStyle(.window)
    }
}

private struct MenuBarIcon: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Image(systemName: model.protection.symbol).accessibilityLabel("Ruzzhound: \(model.protection.title)")
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        if DebugCommands.runIfAsked(model: model) { return }
        #endif
        UNUserNotificationCenter.current().delegate = self
        AppUpdater.shared.start()
        Task {
            await model.start()
            if model.needsSetup { WindowPresenter.shared.show(.setup, model: model) }
        }
    }
}

extension AppDelegate: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions { [.banner, .list] }

    /// A click on a notification shows what was blocked.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        await MainActor.run { WindowPresenter.shared.show(.log, model: model) }
    }
}
