import AppKit
import SwiftUI

/// Opens the three small windows. A menu bar app has no main window that SwiftUI could manage.
@MainActor
final class WindowPresenter {
    enum Kind: String {
        case setup = "Set up Ruzzhound"
        case log = "Connection log"
        case settings = "Ruzzhound Settings"
    }

    static let shared = WindowPresenter()
    private var windows: [Kind: NSWindow] = [:]

    func show(_ kind: Kind, model: AppModel) {
        if windows[kind]?.isVisible != true {
            let view: AnyView = switch kind {
            case .setup: AnyView(SetupGuide())
            case .log: AnyView(LogView())
            case .settings: AnyView(SettingsView())
            }
            let window = NSWindow(contentViewController: NSHostingController(rootView: view.environmentObject(model)))
            window.title = kind.rawValue
            window.styleMask = kind == .log ? [.titled, .closable, .miniaturizable, .resizable] : [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            windows[kind] = window
        }
        NSApp.activate(ignoringOtherApps: true)
        windows[kind]?.makeKeyAndOrderFront(nil)
    }

    /// Keeps the guide visible at the right edge, above System Settings, so both can be seen at once.
    func moveAside(_ kind: Kind) {
        guard let window = windows[kind], let area = window.screen?.visibleFrame else { return }
        window.level = .floating
        let origin = CGPoint(x: area.maxX - window.frame.width - 24, y: area.midY - window.frame.height / 2)
        window.setFrame(CGRect(origin: origin, size: window.frame.size), display: true, animate: true)
    }

    func bringForward(_ kind: Kind) { windows[kind]?.orderFrontRegardless() }

    func close(_ kind: Kind) {
        windows[kind]?.close()
        windows[kind] = nil
    }
}
