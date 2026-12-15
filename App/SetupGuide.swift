import RuzzhoundCore
import SwiftUI

/// First launch, for people who have never opened System Settings. One thing at a time, with a picture of what to click.
/// Each step ends by itself when macOS reports that it is done, and success shows only after a passed self test.
struct SetupGuide: View {
    enum Step: Equatable { case move, welcome, systemSettings, allowFilter, checking, failed, done }

    @EnvironmentObject private var model: AppModel
    @AppStorage(Notifier.blockedKey) private var notifiesBlocked = false
    @State private var hasStarted = false
    @State private var showsHelp = false
    /// Set by DebugSnapshots to draw one step.
    var fixedStep: Step?

    var body: some View {
        VStack(spacing: 0) {
            progress
            Spacer(minLength: 16)
            // A new step replaces the old one, so its parts rise in one after the other.
            VStack(spacing: 18) { content }.id(step)
            Spacer(minLength: 16)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 40)
        .padding(.vertical, 24)
        .frame(width: 500, height: 580)
        .background(Color.canvas)
        .foregroundStyle(Color.ink)
        .onAppear { model.viewAppeared() }
        .onDisappear { model.viewDisappeared() }
        .onChange(of: step) { new in
            showsHelp = false
            if new == .allowFilter || new == .done { WindowPresenter.shared.bringForward(.setup) }
        }
    }

    private var step: Step {
        if let fixedStep { return fixedStep }
        switch model.setupStage {
        case .systemSettings: return .systemSettings
        case .allowFilter: return .allowFilter
        case .checking: return .checking
        case .notStarted: break
        }
        if model.protection == .active { return .done }
        if !model.isInApplicationsFolder { return .move }
        return hasStarted ? .failed : .welcome
    }

    // MARK: Steps

    @ViewBuilder private var content: some View {
        switch step {
        case .move:
            icon.rise(0)
            text("First, move Ruzzhound", "Drag Ruzzhound into your Applications folder. Then open it from there.").rise(1)
            primary("Show me Ruzzhound") { NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL]) }.rise(2)
        case .welcome:
            icon.rise(0)
            text("Meet Ruzzhound", "Your guard dog for the internet. When an app on this Mac tries to connect to Russia, Ruzzhound stops it.").rise(1)
            note("clock", "Setup takes about a minute. Your Mac will ask for your permission twice. We show you exactly where to click.").rise(2)
            primary("Let's go") { begin() }.rise(3)
        case .systemSettings:
            text("Turn on Ruzzhound", "For your safety, only you can switch it on. Here is how.").rise(0)
            demo.rise(1)
            instructions(isNewSettings
                ? ["Click the button below. A list opens.", "Find **Ruzzhound** and turn on its switch.", "Type your Mac password if asked, then click **Done**."]
                : ["Click the button below. A page opens.", "Scroll down to **Security**.", "Click **Allow** next to Ruzzhound. Type your Mac password if asked."]).rise(2)
            VStack(spacing: 10) {
                primary("Open System Settings") {
                    NSWorkspace.shared.open(settingsURL)
                    WindowPresenter.shared.moveAside(.setup)
                }
                waiting("Waiting for you. This window moves on by itself.")
                help
            }
            .rise(3)
        case .allowFilter:
            text("Now click Allow", "Your Mac shows one more question. Click **Allow**.").rise(0)
            AllowFilterDemo().rise(1)
            note("eye.slash", "The question sounds scary, but Ruzzhound only looks at where a connection goes. It never reads what you send.").rise(2)
            waiting("Waiting for you. This window moves on by itself.").rise(3)
        case .checking:
            ShieldEmblem(protection: .starting, size: 84).rise(0)
            text("Checking your protection", "Ruzzhound tests itself. This takes a few seconds.").rise(1)
        case .failed:
            ShieldEmblem(protection: .problem(""), size: 84).rise(0)
            text("That did not work yet", model.errorMessage ?? model.protection.detail).rise(1)
            primary("Try again") { begin() }.rise(2)
        case .done:
            ShieldEmblem(protection: .active, size: 84).rise(0)
            text("You are protected", "Ruzzhound tested itself and it works. Look for the shield at the top right of your screen.").rise(1)
            MenuBarDemo().rise(2)
            VStack(spacing: 0) {
                option("Open Ruzzhound when I start my Mac", isOn: Binding(
                    get: { model.isLaunchedAtLogin }, set: { on in Task { await model.setLaunchAtLogin(on) } }))
                Rectangle().fill(Color.hairline).frame(height: 1).padding(.leading, 14)
                option("Tell me when an app is blocked", isOn: $notifiesBlocked)
            }
            .frame(width: 400).card().rise(3)
            primary("Finish") {
                Task { await Notifier.requestPermission() }
                WindowPresenter.shared.close(.setup)
            }
            .rise(4)
        }
    }

    private func begin() {
        hasStarted = true
        Task { await model.setProtection(true) }
    }

    // MARK: Parts

    private var icon: some View {
        Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 148, height: 148).accessibilityHidden(true)
    }

    private func text(_ title: String, _ message: String) -> some View {
        VStack(spacing: 8) {
            Text(title).font(.system(size: 24, weight: .semibold)).accessibilityAddTraits(.isHeader)
            Text(.init(message)).font(.system(size: 14)).foregroundStyle(Color.inkMuted).lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func note(_ symbol: String, _ message: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol).font(.system(size: 14)).foregroundStyle(Color.brand).frame(width: 20)
            Text(message).font(.system(size: 13)).multilineTextAlignment(.leading).lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(width: 400)
        .card()
    }

    private func instructions(_ lines: [String]) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                HStack(spacing: 10) {
                    Text("\(index + 1)")
                        .font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                        .frame(width: 22, height: 22).background(Circle().fill(Color.brand))
                    Text(.init(line)).font(.system(size: 14))
                }
                .accessibilityElement(children: .combine)
            }
        }
        .frame(width: 400, alignment: .leading)
    }

    private func option(_ title: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) { Text(title).font(.system(size: 13)) }
            .toggleStyle(SpringSwitchStyle()).padding(.horizontal, 14).frame(height: 42)
    }

    private func primary(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(PillButtonStyle(isPrimary: true, isLarge: true)).keyboardShortcut(.defaultAction)
    }

    private func waiting(_ message: String) -> some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text(message).font(.system(size: 12)).foregroundStyle(Color.inkMuted)
        }
    }

    @ViewBuilder private var help: some View {
        if showsHelp {
            Text(.init(isNewSettings
                ? "Quit System Settings and click the button again. Or go there yourself: **Apple menu > System Settings > General > Login Items & Extensions**. Scroll to the bottom and click the **\u{24D8}** next to **Network Extensions**."
                : "Go there yourself: **Apple menu > System Settings > Privacy & Security**, then scroll almost to the bottom."))
                .font(.system(size: 12)).foregroundStyle(Color.inkMuted).fixedSize(horizontal: false, vertical: true)
                .transition(.opacity)
        } else {
            Button("I can't find it") { withAnimation(.easeOut(duration: 0.2)) { showsHelp = true } }
                .buttonStyle(.plain).font(.system(size: 12, weight: .medium)).foregroundStyle(Color.brand)
        }
    }

    private var progress: some View {
        let reached = switch step {
        case .move, .welcome: 1
        case .systemSettings: 2
        case .allowFilter, .checking, .failed: 3
        case .done: 4
        }
        return HStack(spacing: 6) {
            ForEach(1...4, id: \.self) { index in
                Capsule().fill(Color.fill)
                    .overlay(alignment: .leading) {
                        Capsule().fill(step == .done ? Color.good : Color.brand).frame(width: index <= reached ? 44 : 0)
                    }
                    .frame(width: 44, height: 4)
            }
        }
        .animation(Motion.easeOut(0.5), value: reached)
        .accessibilityElement()
        .accessibilityLabel("Step \(reached) of 4")
    }

    // MARK: macOS versions

    /// macOS 15 moved the switch from Privacy & Security to Login Items & Extensions.
    private var isNewSettings: Bool { if #available(macOS 15, *) { true } else { false } }

    @ViewBuilder private var demo: some View {
        if isNewSettings { ExtensionListDemo() } else { PrivacyPaneDemo() }
    }

    /// Opens the exact list, not only System Settings.
    private var settingsURL: URL {
        URL(string: isNewSettings
            ? "x-apple.systempreferences:com.apple.ExtensionsPreferences?extensionPointIdentifier=com.apple.system_extension.network_extension.extension-point"
            : "x-apple.systempreferences:com.apple.preference.security?Security")!
    }
}
