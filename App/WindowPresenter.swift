import AppKit
import SwiftUI

/// Opens the four small windows. A menu bar app has no main window that SwiftUI could manage.
@MainActor
final class WindowPresenter {
    enum Kind: String {
        case setup = "Set up Ruzzhound"
        case log = "Connection Log"
        case settings = "Ruzzhound Settings"
        case check = "Check my Mac"
    }

    static let shared = WindowPresenter()
    private var windows: [Kind: NSWindow] = [:]
    private var logToolbar = LogToolbar()

    func show(_ kind: Kind, model: AppModel) {
        if windows[kind]?.isVisible != true {
            if kind == .log { logToolbar = LogToolbar() }
            let view: AnyView = switch kind {
            case .setup: AnyView(SetupGuide())
            case .log: AnyView(LogView(filter: logToolbar.filter))
            case .settings: AnyView(SettingsView())
            case .check: AnyView(MacCheckView())
            }
            let host = NSHostingController(rootView: view.environmentObject(model))
            // The guide changes size by itself. The others take the size of their content.
            if kind == .setup { host.sizingOptions = [] }
            let window = NSWindow(contentViewController: host)
            window.title = kind.rawValue
            window.styleMask = kind == .log ? [.titled, .closable, .miniaturizable, .resizable] : [.titled, .closable]
            window.isReleasedWhenClosed = false
            if kind == .setup { SetupWindow.shared.prepare(window) }
            if kind == .log { logToolbar.attach(to: window) }
            // Takes its final size first. Centered before that, the wide log ended up half off the screen.
            if kind != .setup { window.setContentSize(host.view.fittingSize) }
            window.center()
            windows[kind] = window
        }
        MenuBarItem.shared.close()
        NSApp.activate(ignoringOtherApps: true)
        windows[kind]?.makeKeyAndOrderFront(nil)
    }

    func isOpen(_ kind: Kind) -> Bool { windows[kind]?.isVisible == true }

    func close(_ kind: Kind) {
        windows[kind]?.close()
        windows[kind] = nil
    }
}
