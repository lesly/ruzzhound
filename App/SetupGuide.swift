import RuzzhoundCore
import SwiftUI

/// First launch, for people who have never opened System Settings. One thing at a time, with a picture of what to click.
/// Each step ends by itself when macOS reports that it is done, and success shows only after proof that the filter works.
struct SetupGuide: View {
    enum Step: Equatable { case move, welcome, systemSettings, allowFilter, checking, failed, done }

    @EnvironmentObject private var model: AppModel
    @ObservedObject private var window = SetupWindow.shared
    @AppStorage(Notifier.blockedKey) private var notifiesBlocked = false
    @State private var hasStarted = false
    @State private var showsHelp = false
    /// Set by DebugSnapshots to draw one step.
    var fixedStep: Step?
    var fixedCard = false

    var body: some View {
        Group {
            if fixedCard || window.isCard, step == .systemSettings || step == .allowFilter {
                card.frame(width: SetupWindow.cardSize.width, height: fixedStep == nil ? nil : SetupWindow.cardSize.height)
            } else {
                full.frame(width: SetupWindow.fullSize.width, height: fixedStep == nil ? nil : SetupWindow.fullSize.height)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: fixedStep == nil ? .infinity : nil, maxHeight: fixedStep == nil ? .infinity : nil)
        .background(Color.canvas)
        .foregroundStyle(Color.ink)
        .ignoresSafeArea()
        .onAppear { model.viewAppeared() }
        .onDisappear { model.viewDisappeared() }
        .onChange(of: step) { new in
            showsHelp = false
            switch new {
            case .systemSettings: window.move(to: .besideSettings)
            case .allowFilter: window.move(to: .card)
            default: window.move(to: .center)
            }
        }
    }

    private var full: some View {
        VStack(spacing: 0) {
            SetupSteps(current: stepNumber, hasFailed: step == .failed)
            Spacer(minLength: 14)
            // A new step replaces the old one, so its parts rise in one after the other.
            VStack(spacing: 18) { content }.id(step)
            Spacer(minLength: 14)
        }
        .padding(.horizontal, 40)
        .padding(.top, 40)
        .padding(.bottom, 22)
    }

    /// What is left of the guide beside System Settings: the picture, one sentence and a way to open the list again.
    private var card: some View {
        VStack(spacing: 12) {
            Text("Step \(stepNumber) of \(SetupSteps.names.count)")
                .font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                .padding(.horizontal, 10).frame(height: 22).background(Capsule().fill(Color.brand))
            Text(step == .allowFilter ? "Now click Allow" : "Turn on Ruzzhound").font(.system(size: 18, weight: .semibold))
            Group {
                if step == .allowFilter { AllowFilterDemo() } else { demo }
            }
            .scaleEffect(0.65).frame(width: 260, height: 124)
            Text(.init(step == .allowFilter
                ? "Your Mac asks one more question. Click **Allow**."
                : isNewSettings
                    ? "Turn on the switch next to **Ruzzhound**. Type your Mac password if asked, then click **Done**."
                    : "Click **Allow** next to Ruzzhound. Type your Mac password if asked."))
                .font(.system(size: 13)).fixedSize(horizontal: false, vertical: true)
            if step == .systemSettings {
                Button("Show me the list") { NSWorkspace.shared.open(settingsURL) }.buttonStyle(PillButtonStyle())
            }
            waiting("Waiting for you")
        }
        .padding(.horizontal, 20)
        .padding(.top, 24)
        .padding(.bottom, 14)
    }

    private var stepNumber: Int {
        switch step {
        case .move, .welcome: 1
        case .systemSettings: 2
        case .allowFilter: 3
        case .failed: model.errorMessage == nil ? 4 : 3
        case .checking, .done: 4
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
                ? ["If your Mac shows a message first, click **OK**.", "Click the button below. A list opens.", "Find **Ruzzhound** and turn on its switch.", "Type your Mac password if asked, then click **Done**."]
                : ["If your Mac shows a message first, click **OK**.", "Click the button below. A page opens.", "Scroll down to **Security**.", "Click **Allow** next to Ruzzhound. Type your Mac password if asked."]).rise(2)
            VStack(spacing: 10) {
                primary("Open System Settings") { NSWorkspace.shared.open(settingsURL) }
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
            if let message = model.errorMessage {
                text("That did not work yet", message).rise(1)
            } else if model.testBlockers.isEmpty {
                text("Ruzzhound can't see your connections yet", "Click Try again. If it still does not work, restart your Mac and open Ruzzhound again.").rise(1)
            } else {
                text("Another app may be in the way", "These apps also control connections, so they can hide them from Ruzzhound. Pause them for a moment, then click Try again. You can turn them back on afterwards.").rise(1)
                blockers.rise(2)
            }
            VStack(spacing: 12) {
                primary("Try again") { begin() }
                Button("Finish later") { WindowPresenter.shared.close(.setup) }
                    .buttonStyle(.plain).font(.system(size: 13, weight: .medium)).foregroundStyle(Color.brand)
            }
            .rise(3)
        case .done:
            ShieldEmblem(protection: .active, size: 84).rise(0)
            text("You are protected", "Ruzzhound checked itself and it works. Look for the shield at the top right of your screen.").rise(1)
            MenuBarDemo().rise(2)
            if !model.testBlockers.isEmpty {
                note("checkmark.circle", "\(model.testBlockers.map(\.name).formatted()) may have stopped our test first. That is fine: Ruzzhound sees your other connections.").rise(2)
            }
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

    private var blockers: some View {
        HStack(spacing: 18) {
            ForEach(model.testBlockers.prefix(4)) { app in
                VStack(spacing: 4) {
                    Image(nsImage: app.icon).resizable().frame(width: 40, height: 40)
                    Text(app.name).font(.system(size: 12)).lineLimit(1)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(14).frame(width: 400).card()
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
