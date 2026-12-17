import RuzzhoundCore
import SwiftUI

struct SettingsView: View {
    enum Tab: String, CaseIterable, Identifiable {
        case general = "General", protection = "Protection", updates = "Updates", about = "About"
        var id: Self { self }
        var symbol: String {
            switch self {
            case .general: "slider.horizontal.3"
            case .protection: "checkmark.shield"
            case .updates: "arrow.triangle.2.circlepath"
            case .about: "info.circle"
            }
        }
    }

    @EnvironmentObject private var model: AppModel
    @AppStorage(Notifier.blockedKey) private var notifiesBlocked = false
    @ObservedObject private var updater = AppUpdater.shared
    @State var tab = Tab.general
    @State private var isConfirmingUninstall = false
    @State private var isConfirmingClear = false

    private let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Rectangle().fill(Color.hairline).frame(width: 1)
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    switch tab {
                    case .general: general
                    case .protection: protection
                    case .updates: updates
                    case .about: about
                    }
                    if let message = model.errorMessage {
                        Text(message).font(.system(size: 12)).foregroundStyle(Color.badText).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, 30).padding(.vertical, 26)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            // A new tab starts at its top.
            .id(tab)
            .background(Color.page)
        }
        .frame(width: 760, height: 502)
        .foregroundStyle(Color.ink)
        .onAppear { model.viewAppeared() }
        .onDisappear { model.viewDisappeared() }
        .alert("Clear connection history?", isPresented: $isConfirmingClear) {
            Button("Clear history", role: .destructive) { Task { await model.clearLog() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes the recorded connections. It cannot be undone.")
        }
        .alert("Uninstall Ruzzhound?", isPresented: $isConfirmingUninstall) {
            Button("Uninstall", role: .destructive) { Task { await model.uninstall() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This stops the protection, deletes the history and moves the app to the Trash. macOS may ask for your password. Other security apps are not changed.")
        }
    }

    // MARK: Sidebar

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 9) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 34, height: 34).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Ruzzhound").font(.system(size: 13, weight: .bold))
                    Text("Preferences").font(.system(size: 11)).foregroundStyle(Color.inkMuted)
                }
            }
            .padding(.horizontal, 7).padding(.bottom, 20)
            ForEach(Tab.allCases) { item in
                SidebarButton(title: item.rawValue, symbol: item.symbol, isSelected: tab == item) { tab = item }
            }
            Spacer()
            Text("Version \(version)").font(.system(size: 11)).foregroundStyle(Color.inkMuted).padding(.horizontal, 9)
        }
        .padding(.horizontal, 11).padding(.vertical, 18)
        .frame(width: 190, alignment: .leading)
        .background(Color.side)
    }

    // MARK: General

    @ViewBuilder private var general: some View {
        header("General", "Choose how Ruzzhound runs on your Mac.")
        SettingsGroup("Startup") {
            switchRow(
                "Open Ruzzhound at login", "Shows the menu bar icon and warnings after you log in.",
                isOn: Binding(get: { model.isLaunchedAtLogin }, set: { on in Task { await model.setLaunchAtLogin(on) } }))
        } note: {
            "Protection runs after a restart even if this setting is off."
        }
        SettingsGroup("Notifications") {
            switchRow(
                "Blocked app notifications", "Show a notification when an app is blocked, at most once an hour per app.",
                isOn: $notifiesBlocked)
        }
    }

    // MARK: Protection

    @ViewBuilder private var protection: some View {
        header("Protection", "Manage blocking rules, apps and connection history.")
        SettingsGroup("Blocking rules") {
            row("Lists", listsDetail) {
                if model.isUpdatingLists || model.status?.isUpdating == true {
                    ProgressView().controlSize(.small)
                } else {
                    Button("Update now") { Task { await model.updateLists() } }.buttonStyle(SmallButtonStyle()).disabled(model.needsSetup)
                }
            }
            line
            switchRow(
                "Also block by site name",
                "Includes names such as .ru, .by, .ir, .kp and yandex.net, even if hosted elsewhere. Follows your selected countries. If macOS does not know the name, Ruzzhound looks for it at the start of the connection and keeps nothing else.",
                isOn: Binding(
                    get: { (model.status?.policy ?? Policy()).usesSiteNames }, set: { on in Task { await model.setSiteNames(on) } }))
                .disabled(model.needsSetup)
            line
            switchRow(
                "Also block propaganda sites",
                "Such as the Pravda network, copies of real newspapers, and outlets banned in the EU, wherever they are hosted. Only sites that a government, the EU or a known research team named in public.",
                isOn: Binding(
                    get: { (model.status?.policy ?? Policy()).blocksPropaganda }, set: { on in Task { await model.setPropaganda(on) } }))
                .disabled(model.needsSetup)
        } note: {
            "Browsers can hide site names from Ruzzhound. Some services hosted outside the selected countries, and traffic inside some VPNs or proxies, can still get through."
        }
        SettingsGroup("Apps") {
            row("Check my Mac", "Look in your apps for Russian makers and Russian tracking code.") {
                Button("Check…") { WindowPresenter.shared.show(.check, model: model) }.buttonStyle(SmallButtonStyle())
            }
            ForEach((model.status?.policy.blockedApps ?? []).sorted { $0.name < $1.name }, id: \.key) { app in
                line
                row(app.name, "Blocked by you, wherever it connects to.") {
                    Button("Allow app") { Task { await model.setBlocked(app, false) } }.buttonStyle(SmallButtonStyle())
                }
            }
        }
        if let unblocked = model.status?.policy.unblocked.sorted(), !unblocked.isEmpty {
            SettingsGroup("Unblocked by you") {
                ForEach(unblocked, id: \.self) { destination in
                    if destination != unblocked.first { line }
                    row(destination, nil) {
                        Button("Block again") { Task { await model.setUnblocked(destination, false) } }.buttonStyle(SmallButtonStyle())
                    }
                }
            }
        }
        SettingsGroup("Connection history") {
            row("Clear connection history", "Remove the recorded connection history.") {
                Button("Clear history…") { isConfirmingClear = true }.buttonStyle(SmallButtonStyle()).disabled(model.needsSetup)
            }
        }
    }

    private var listsDetail: String {
        if let error = model.status?.updateError { return "Not everything was updated: \(error). What is missing stays as it was." }
        return "Refresh the addresses and site names used for blocking. Happens by itself once a day."
    }

    // MARK: Updates

    @ViewBuilder private var updates: some View {
        header("Updates", "Keep Ruzzhound up to date.")
        SettingsGroup("Software updates") {
            row("Installed version", "Ruzzhound \(version)") {
                Button("Check now") { AppUpdater.shared.checkNow() }.buttonStyle(SmallButtonStyle()).disabled(!updater.canCheck)
            }
            line
            switchRow(
                "Install app updates automatically",
                updater.installsByItself
                    ? "Checks once a day and installs when all Ruzzhound windows are closed."
                    : "Checks once a day and asks before installing.",
                isOn: $updater.installsByItself)
        }
    }

    // MARK: About

    @ViewBuilder private var about: some View {
        HStack(spacing: 13) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 52, height: 52).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Ruzzhound").font(.system(size: 22, weight: .bold)).accessibilityAddTraits(.isHeader)
                Text("Version \(version) · Open source for macOS").font(.system(size: 12)).foregroundStyle(Color.inkMuted)
            }
        }
        SettingsGroup("Creator") {
            HStack(spacing: 10) {
                Image("Creator").resizable().frame(width: 36, height: 36).clipShape(Circle()).accessibilityHidden(true)
                titles("Lesly Garreau", "Independent developer")
                Spacer()
                Link(destination: URL(string: "https://leslygarreau.com/")!) {
                    HStack(spacing: 5) {
                        Text("leslygarreau.com").font(.system(size: 12, weight: .medium))
                        Image(systemName: "arrow.up.right.square").font(.system(size: 11))
                    }
                    .foregroundStyle(Color.link)
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
        }
        SettingsGroup("More apps by Lesly") {
            OtherApp(name: "OctoCode", detail: "Manage your coding agents on one canvas.", link: "https://getoctocode.com/")
            line
            OtherApp(name: "Penflow", detail: "A quiet place to write your novel.", link: "https://penflow.dev/")
            line
            OtherApp(name: "Thoughtloft", detail: "A notebook that brings your old ideas back.", link: "https://thoughtloft.app/")
        }
        VStack(alignment: .leading, spacing: 6) {
            groupTitle("Data sources")
            // The first two are worded as their licenses ask.
            Text("[Powered by IPDENY.COM IP database](https://www.ipdeny.com)  ·  [IP Geolocation by DB-IP](https://db-ip.com)  ·  [Site names by v2fly](https://github.com/v2fly/domain-list-community)")
                .font(.system(size: 11, weight: .medium)).tint(Color.link)
        }
        VStack(spacing: 11) {
            line
            HStack {
                Text("Remove the app and its protection.").font(.system(size: 11)).foregroundStyle(Color.inkMuted)
                Spacer()
                Button("Uninstall Ruzzhound…") { isConfirmingUninstall = true }.buttonStyle(SmallButtonStyle(isDanger: true))
            }
        }
    }

    // MARK: Pieces

    private func header(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 25, weight: .bold)).tracking(-0.5).accessibilityAddTraits(.isHeader)
            Text(detail).font(.system(size: 13)).foregroundStyle(Color.inkMuted)
        }
    }

    private func row(_ name: String, _ detail: String?, @ViewBuilder control: () -> some View) -> some View {
        HStack(spacing: 20) {
            titles(name, detail)
            Spacer(minLength: 0)
            control()
        }
        .padding(.horizontal, 13).padding(.vertical, 11)
    }

    private func switchRow(_ name: String, _ detail: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) { titles(name, detail) }.toggleStyle(SpringSwitchStyle())
            .padding(.horizontal, 13).padding(.vertical, 11)
    }

    private var line: some View { Rectangle().fill(Color.hairline).frame(height: 1) }
}

private func groupTitle(_ title: String) -> some View {
    Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.inkMuted).accessibilityAddTraits(.isHeader)
}

private func titles(_ name: String, _ detail: String?) -> some View {
    VStack(alignment: .leading, spacing: 3) {
        Text(name).font(.system(size: 13, weight: .semibold))
        if let detail {
            Text(detail).font(.system(size: 11.5)).foregroundStyle(Color.inkMuted).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 380, alignment: .leading)
        }
    }
    .multilineTextAlignment(.leading)
}

/// A title, rows in a frame, and sometimes a remark under them.
private struct SettingsGroup<Rows: View>: View {
    let title: String
    @ViewBuilder let rows: Rows
    var note: String?

    init(_ title: String, @ViewBuilder rows: () -> Rows, note: () -> String? = { nil }) {
        self.title = title
        self.rows = rows()
        self.note = note()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            groupTitle(title)
            VStack(spacing: 0) { rows }
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.surface))
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Color.hairline, lineWidth: 1))
            if let note {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: "info.circle").font(.system(size: 12)).accessibilityHidden(true)
                    Text(note).font(.system(size: 11.5)).fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(Color.inkMuted)
                .padding(.horizontal, 12).padding(.vertical, 9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.side))
            }
        }
    }
}

private struct SidebarButton: View {
    let title: String
    let symbol: String
    let isSelected: Bool
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: symbol).font(.system(size: 13, weight: .medium)).frame(width: 18)
                Text(title).font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                Spacer(minLength: 0)
            }
            .foregroundStyle(isSelected ? Color.selectedInk : Color.ink)
            .padding(.horizontal, 9).frame(height: 36)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous).fill(isSelected ? Color.selected : Color.fill)
                    .opacity(isSelected || isHovered ? 1 : 0))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct OtherApp: View {
    /// Also the name of its icon in the assets.
    let name: String
    let detail: String
    let link: String
    @State private var isHovered = false

    var body: some View {
        Link(destination: URL(string: link)!) {
            HStack(spacing: 12) {
                Image(name).resizable().frame(width: 32, height: 32)
                    .clipShape(RoundedRectangle(cornerRadius: 7.5, style: .continuous)).accessibilityHidden(true)
                titles(name, detail)
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.right.square").font(.system(size: 11)).foregroundStyle(Color.inkMuted)
            }
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(Color.fill.opacity(isHovered ? 0.5 : 0))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help("Opens \(link)")
    }
}
