import RuzzhoundCore
import SwiftUI

/// First launch: explain, get the two macOS permissions, then show success only when the filter passed its self test.
struct SetupView: View {
    @EnvironmentObject private var model: AppModel
    @State private var hasStarted = false

    var body: some View {
        VStack(spacing: 22) {
            progress
            Spacer(minLength: 0)
            Group {
                if step == .welcome || step == .move {
                    Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 92, height: 92)
                } else {
                    ShieldEmblem(protection: model.protection, size: 80).frame(height: 92)
                }
            }
            .accessibilityHidden(true)
            // A new step replaces the old one, so its lines rise in one after the other.
            VStack(spacing: 8) {
                Text(title).font(.system(size: 20, weight: .semibold)).rise(0)
                Text(message)
                    .font(.system(size: 13)).foregroundStyle(Color.inkMuted).lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true).rise(1)
                actions.padding(.top, 14).rise(2)
            }
            .id(step)
            Spacer(minLength: 0)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 44)
        .padding(.vertical, 24)
        .frame(width: 460, height: 420)
        .background(Color.canvas)
        .foregroundStyle(Color.ink)
        .onAppear { model.viewAppeared() }
        .onDisappear { model.viewDisappeared() }
    }

    private enum Step { case move, welcome, approve, check, failed, done }

    private var step: Step {
        if model.protection == .active { return .done }
        if !model.isInApplicationsFolder { return .move }
        if !hasStarted { return .welcome }
        if model.errorMessage != nil { return .failed }
        switch model.protection {
        case .permissionRequired: return .approve
        case .problem: return .failed
        default: return .check
        }
    }

    private var reachedSteps: Int {
        switch step {
        case .move, .welcome: 1
        case .approve, .failed: 2
        case .check: 3
        case .done: 4
        }
    }

    private var progress: some View {
        HStack(spacing: 6) {
            ForEach(1...4, id: \.self) { index in
                Capsule().fill(Color.fill)
                    .overlay(alignment: .leading) {
                        Capsule().fill(step == .done ? Color.good : Color.brand)
                            .frame(width: index <= reachedSteps ? 44 : 0)
                    }
                    .frame(width: 44, height: 4)
            }
        }
        .animation(Motion.easeOut(0.5), value: reachedSteps)
        .accessibilityElement()
        .accessibilityLabel("Step \(reachedSteps) of 4")
    }

    private var title: String {
        switch step {
        case .move: "Move Ruzzhound first"
        case .welcome: "Welcome to Ruzzhound"
        case .approve: "Allow Ruzzhound in System Settings"
        case .check: "Almost there"
        case .failed: "Protection is not working yet"
        case .done: "Protection active"
        }
    }

    private var message: String {
        switch step {
        case .move:
            "Drag Ruzzhound into your Applications folder, then open it from there. macOS only allows network filters from that folder."
        case .welcome:
            "Ruzzhound sniffs out connections to Russia and stops them. Belarus is blocked from the start too, and you can add Iran and North Korea. It never records or sends your browsing."
        case .approve: approvalHelp
        case .check:
            "If macOS asks whether Ruzzhound may filter network content, choose Allow. Ruzzhound then loads the country lists and checks the filter."
        case .failed: model.errorMessage ?? model.protection.detail
        case .done:
            "Ruzzhound checked the network filter and it works. You can close this window. Ruzzhound lives in your menu bar."
        }
    }

    @ViewBuilder private var actions: some View {
        switch step {
        case .move, .check: EmptyView()
        case .welcome: primary("Turn on protection") { begin() }
        case .approve: primary("Open System Settings") { NSWorkspace.shared.open(approvalURL) }
        case .failed: primary("Try again") { begin() }
        case .done:
            primary("Done") {
                Task { await Notifier.requestPermission() }
                WindowPresenter.shared.close(.setup)
            }
        }
    }

    private func primary(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action).buttonStyle(PillButtonStyle(isPrimary: true)).keyboardShortcut(.defaultAction)
    }

    private func begin() {
        hasStarted = true
        Task { await model.setProtection(true) }
    }

    private var approvalHelp: String {
        if #available(macOS 15, *) {
            "Click the button below and turn on Ruzzhound in the list. If another page opens: General, Login Items & Extensions, then the info button next to Network Extensions. This window continues by itself."
        } else {
            "Open Privacy & Security, scroll down to Security, and click Allow next to Ruzzhound. This window continues by itself."
        }
    }

    private var approvalURL: URL {
        if #available(macOS 15, *) {
            URL(string: "x-apple.systempreferences:com.apple.ExtensionsPreferences?extensionPointIdentifier=com.apple.system_extension.network_extension.extension-point")!
        } else {
            URL(string: "x-apple.systempreferences:com.apple.preference.security?Security")!
        }
    }
}
