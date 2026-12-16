import RuzzhoundCore
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @AppStorage(Notifier.blockedKey) private var notifiesBlocked = false
    @ObservedObject private var updater = AppUpdater.shared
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
                    note("Not everything was updated: \(error). What is missing stays as it was.")
                }
                Toggle("Also block by site name", isOn: Binding(
                    get: { (model.status?.policy ?? Policy()).usesSiteNames }, set: { on in Task { await model.setSiteNames(on) } }))
                    .toggleStyle(SpringSwitchStyle()).disabled(model.needsSetup)
                note("Blocks names such as .ru, .by, .ir and .kp, and services such as yandex.net, even when their server is in another country. When macOS does not know the name, Ruzzhound reads it at the start of the connection. It never reads what an app sends.")
                LabeledContent("Connection history") {
                    Button("Clear") { isConfirmingClear = true }.disabled(model.needsSetup)
                }
                LabeledContent("Russian code in your apps") {
                    Button("Check my Mac") { WindowPresenter.shared.show(.check, model: model) }
                }
            }
            if let apps = model.status?.policy.blockedApps, !apps.isEmpty {
                Section("Apps blocked by you") {
                    ForEach(apps.sorted { $0.name < $1.name }, id: \.key) { app in
                        LabeledContent(app.name) { Button("Allow app") { Task { await model.setBlocked(app, false) } } }
                    }
                }
            }
            if let unblocked = model.status?.policy.unblocked, !unblocked.isEmpty {
                Section("Unblocked by you") {
                    ForEach(unblocked.sorted(), id: \.self) { destination in
                        LabeledContent(destination) {
                            Button("Block again") { Task { await model.setUnblocked(destination, false) } }
                        }
                    }
                }
            }
            Section("About") {
                LabeledContent("Version", value: version)
                LabeledContent("App updates") { Button("Check now") { AppUpdater.shared.checkNow() } }
                Toggle("Install app updates automatically", isOn: $updater.installsByItself)
                    .toggleStyle(SpringSwitchStyle())
                note(updater.installsByItself
                    ? "Ruzzhound looks for a new version once a day and installs it when none of its windows is open."
                    : "Ruzzhound looks for a new version once a day and asks before installing it.")
                note("Ruzzhound blocks the addresses and site names it knows for the countries you select. Some services hosted elsewhere, and traffic inside some VPNs and proxies, can still get through.")
                Link("Powered by IPDENY.COM IP database", destination: URL(string: "https://www.ipdeny.com")!)
                    .font(.caption)
                Link("IP Geolocation by DB-IP", destination: URL(string: "https://db-ip.com")!).font(.caption)
            }
            Section {
                Button("Uninstall Ruzzhound", role: .destructive) { isConfirmingUninstall = true }
                if let message = model.errorMessage { Text(message).font(.caption).foregroundStyle(Color.badText) }
            }
        }
        .formStyle(.grouped)
        .frame(width: 440, height: 660)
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
