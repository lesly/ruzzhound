import RuzzhoundCore
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @AppStorage(Notifier.blockedKey) private var notifiesBlocked = false
    @State private var isConfirmingUninstall = false
    @State private var isConfirmingClear = false

    private let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""

    var body: some View {
        Form {
            Section {
                Toggle("Open Ruzzhound at login", isOn: Binding(
                    get: { model.isLaunchedAtLogin }, set: { on in Task { await model.setLaunchAtLogin(on) } }))
                    .toggleStyle(SpringSwitchStyle())
                note("Protection runs after a restart even when this is off. This only controls the menu bar icon and the warnings.")
                Toggle("Tell me when an app is blocked", isOn: $notifiesBlocked)
                    .toggleStyle(SpringSwitchStyle())
                    .onChange(of: notifiesBlocked) { on in
                        if on { Task { await Notifier.requestPermission() } }
                    }
                note("At most once an hour for each app.")
            }
            Section {
                LabeledContent("Country lists") {
                    if model.isUpdatingLists || model.status?.isUpdating == true {
                        ProgressView().controlSize(.small)
                    } else {
                        Button("Update now") { Task { await model.updateLists() } }.disabled(model.needsSetup)
                    }
                }
                if let error = model.status?.updateError {
                    note("The last update failed: \(error). The previous lists are still in use.")
                }
                LabeledContent("Connection history") {
                    Button("Clear") { isConfirmingClear = true }.disabled(model.needsSetup)
                }
            }
            Section("About") {
                LabeledContent("Version", value: version)
                LabeledContent("App updates") { Button("Check now") { AppUpdater.shared.checkNow() } }
                note("Ruzzhound looks for a new version once a day and asks before installing it.")
                note("Ruzzhound blocks known IP ranges of the countries you select. A service from one of those countries that is hosted elsewhere, and traffic inside some VPNs and proxies, can still get through.")
                Link("Powered by IPDENY.COM IP database", destination: URL(string: "https://www.ipdeny.com")!)
                    .font(.caption)
            }
            Section {
                Button("Uninstall Ruzzhound", role: .destructive) { isConfirmingUninstall = true }
                if let message = model.errorMessage { Text(message).font(.caption).foregroundStyle(.red) }
            }
        }
        .formStyle(.grouped)
        .frame(width: 440, height: 600)
        .onAppear { model.viewAppeared() }
        .onDisappear { model.viewDisappeared() }
        .alert("Clear the connection history?", isPresented: $isConfirmingClear) {
            Button("Clear", role: .destructive) { Task { await model.clearLog() } }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Uninstall Ruzzhound?", isPresented: $isConfirmingUninstall) {
            Button("Uninstall", role: .destructive) { Task { await model.uninstall() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This stops the protection, deletes the history and moves the app to the Trash. macOS may ask for your password. Other security apps are not changed.")
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}
