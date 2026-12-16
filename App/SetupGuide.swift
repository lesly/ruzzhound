import RuzzhoundCore
import SwiftUI

/// First launch, for people who have never opened System Settings. One thing at a time, with a picture of what to click.
/// Each step ends by itself when macOS reports that it is done, and success shows only after proof that the filter works.
/// The order and the pictures follow a filmed installation on macOS 27.
struct SetupGuide: View {
    enum Step: Equatable { case move, welcome, systemSettings, allowFilter, checking, failed, done }

    @EnvironmentObject private var model: AppModel
    @ObservedObject private var window = SetupWindow.shared
    @AppStorage(Notifier.blockedKey) private var notifiesBlocked = false
    @State private var hasStarted = false
    @State private var showsHelp = false
    @State private var isMoving = false
    @State private var moveProblem: String?
    /// Set by DebugSnapshots to draw one step.
    var fixedStep: Step?
    var fixedPhase: SetupWindow.Phase?

    var body: some View {
        Group {
            if isCardStep, window.isCard || fixedStep != nil {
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
        .onAppear {
            model.viewAppeared()
            // Closed and opened again while macOS was still waiting for an answer.
            if fixedStep == nil, isCardStep { follow(step, isReopened: true) }
        }
        .onDisappear { model.viewDisappeared() }
        .onChange(of: step) { new in
            showsHelp = false
            follow(new)
        }
    }

    /// Puts the window where the step needs it.
    private func follow(_ step: Step, isReopened: Bool = false) {
        switch step {
        case .systemSettings: window.guideToSwitch(isReopened: isReopened) { openList() }
        case .allowFilter: window.stayAside()
        case .checking, .done:
            window.closeSettings()
            window.expand()
        case .move, .welcome, .failed: window.expand()
        }
    }

    private var isCardStep: Bool { step == .systemSettings || step == .allowFilter }

    private var full: some View {
        VStack(spacing: 0) {
            SetupSteps(current: stepNumber, outcome: step == .failed ? .failed : step == .done ? .finished : .running)
            Spacer(minLength: 14)
            // A new step replaces the old one, so its parts rise in one after the other.
            VStack(spacing: 18) { content }.id(step)
            Spacer(minLength: 14)
        }
        .padding(.horizontal, 40)
        .padding(.top, 40)
        .padding(.bottom, 22)
    }

    // MARK: The card beside macOS's own windows

    private var card: some View {
        VStack(spacing: 0) {
            SetupSteps(current: stepNumber, isCompact: true)
            Spacer(minLength: 8)
            VStack(spacing: 14) { cardContent }.id(cardKey).transition(.opacity)
            Spacer(minLength: 8)
        }
        .animation(.easeOut(duration: 0.2), value: cardKey)
        .padding(.horizontal, 20)
        .padding(.top, 34)
        .padding(.bottom, 16)
    }

    private var phase: SetupWindow.Phase { fixedPhase ?? window.phase }
    private var cardKey: String { step == .allowFilter ? "allow" : "\(phase)" }

    @ViewBuilder private var cardContent: some View {
        if step == .allowFilter {
            cardText("Now click Allow", "Click **Allow**, the grey button. The blue one says Don't Allow.")
            AllowFilterDemo()
            small("Ruzzhound only looks at where a connection goes, by address and site name. It keeps nothing of what you send.")
        } else {
            switch phase {
            case .message:
                cardText("Click OK", "Your Mac shows a message about Ruzzhound. Click **OK**.")
                MessageDemo()
                small("The next page opens by itself.")
            case .opening:
                ShieldEmblem(protection: .starting, size: 64)
                cardText("One moment", "System Settings is opening. This can take a few seconds.")
            case .list, .closed:
                cardText("Turn on Ruzzhound", isNewSettings
                    ? "Turn on the switch next to **Ruzzhound**. Type your Mac password if asked."
                    : "Click **Allow** next to Ruzzhound. Type your Mac password if asked.")
                demo.scaleEffect(0.65).frame(width: 260, height: 124)
                if phase == .closed || showsHelp {
                    Button("Open the list again") { openList() }.buttonStyle(PillButtonStyle(isPrimary: true))
                }
                if showsHelp {
                    small(isNewSettings
                        ? "Or go there yourself: **General > Login Items & Extensions**, at the bottom click the **\u{24D8}** next to **Network Extensions**."
                        : "Or go there yourself: **Privacy & Security**, almost at the bottom.")
                } else {
                    Button("I can't find it") { withAnimation(.easeOut(duration: 0.2)) { showsHelp = true } }
                        .buttonStyle(.plain).font(.system(size: 12, weight: .medium)).foregroundStyle(Color.link)
                }
            }
        }
    }

    private func cardText(_ title: String, _ message: String) -> some View {
        VStack(spacing: 6) {
            Text(title).font(.system(size: 18, weight: .semibold)).accessibilityAddTraits(.isHeader)
            Text(.init(message)).font(.system(size: 13)).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func small(_ message: String) -> some View {
        Text(.init(message)).font(.system(size: 12)).foregroundStyle(Color.inkMuted).fixedSize(horizontal: false, vertical: true)
    }

    private func openList() {
        window.openSettings(settingsURL)
    }

    private var stepNumber: Int {
        switch step {
        case .move, .welcome: 1
        case .systemSettings: 2
        case .allowFilter: 3
        case .failed: model.errorMessage == nil || model.hasOldLists ? 4 : 3
        case .checking, .done: 4
        }
    }

    private var step: Step {
        if let fixedStep { return fixedStep }
        switch model.setupStage {
        case .systemSettings: return .systemSettings
        case .allowFilter: return .allowFilter
        case .checking: return .checking
        case .preparing: return .welcome
        case .notStarted: break
        }
        if !model.isInApplicationsFolder { return .move }
        if model.protection == .active { return .done }
        return hasStarted ? .failed : .welcome
    }

    // MARK: Steps

    @ViewBuilder private var content: some View {
        switch step {
        case .move:
            icon.rise(0)
            text("First, a good home", "Ruzzhound has to live in your Applications folder. It can move there by itself.").rise(1)
            if let moveProblem {
                text("", moveProblem).rise(2)
            } else if isMoving {
                waiting("Moving").rise(2)
            } else {
                primary("Move and open") { move() }.rise(2)
            }
        case .welcome:
            icon.rise(0)
            text("Meet Ruzzhound", "Your guard dog for the internet. When an app on this Mac tries to connect to Russia or Belarus, Ruzzhound stops it. You can change the countries at any time.").rise(1)
            note("clock", "Setup takes about a minute. Your Mac will ask for your permission twice. We show you exactly where to click.").rise(2)
            Group {
                if model.setupStage == .preparing {
                    waiting("Getting ready").frame(height: 42)
                } else {
                    primary("Let's go") { begin() }
                }
            }
            .rise(3)
        case .systemSettings, .allowFilter:
            EmptyView()  // shown as a card
        case .checking:
            ShieldEmblem(protection: .starting, size: 84).rise(0)
            text("Checking your protection", "Ruzzhound tests itself. This takes a few seconds.").rise(1)
        case .failed:
            ShieldEmblem(protection: .problem(""), size: 84).rise(0)
            if model.hasOldLists {
                text("The country lists are old", "Ruzzhound blocks connections, but with lists that are more than two weeks old, and it could not get new ones. Check your internet connection, then click Try again.").rise(1)
            } else if let message = model.errorMessage {
                text("That did not work yet", message).rise(1)
            } else if model.testBlockers.isEmpty {
                text("Ruzzhound is not ready yet", "\(problem)Click Try again. If it still does not work, restart your Mac and open Ruzzhound again.").rise(1)
            } else {
                text("Another app may be in the way", "These apps also control connections, so they can hide them from Ruzzhound. Pause them for a moment, then click Try again. You can turn them back on afterwards.").rise(1)
                blockers.rise(2)
            }
            VStack(spacing: 12) {
                primary("Try again") { begin() }
                Button("Finish later") { WindowPresenter.shared.close(.setup) }
                    .buttonStyle(.plain).font(.system(size: 13, weight: .medium)).foregroundStyle(Color.link)
            }
            .rise(3)
        case .done:
            ShieldEmblem(protection: .active, size: 84).rise(0)
            text("You are protected", "Ruzzhound checked itself and it works. It lives in the shield at the top right of your screen. Click Finish to see it.").rise(1)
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
            primary("Finish") { MenuBarItem.shared.openAfterSetup() }
            .rise(4)
        }
    }

    /// What the filter reported, to put before the advice.
    private var problem: String { if case .problem(let reason) = model.protection { "\(reason) " } else { "" } }

    private func move() {
        isMoving = true
        Task {
            do { try await SelfInstaller.moveToApplications() } catch { moveProblem = error.localizedDescription }
            isMoving = false
        }
    }

    private func begin() {
        hasStarted = true
        window.begin()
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

    // MARK: macOS versions

    /// macOS 15 moved the switch from Privacy & Security to Login Items & Extensions.
    private var isNewSettings: Bool { if #available(macOS 15, *) { true } else { false } }

    @ViewBuilder private var demo: some View {
        if isNewSettings { ExtensionListDemo() } else { PrivacyPaneDemo() }
    }

    /// Opens the exact list, not only System Settings.
    var settingsURL: URL {
        URL(string: isNewSettings
            ? "x-apple.systempreferences:com.apple.ExtensionsPreferences?extensionPointIdentifier=com.apple.system_extension.network_extension.extension-point"
            : "x-apple.systempreferences:com.apple.preference.security?Security")!
    }
}
