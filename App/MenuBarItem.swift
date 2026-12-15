import AppKit
import Combine
import SwiftUI

/// The shield in the menu bar and the menu under it. Ours rather than SwiftUI's `MenuBarExtra`, which gives no way to
/// open the menu from code: the setup guide ends by opening it, so people see where Ruzzhound lives.
@MainActor
final class MenuBarItem: NSObject, NSPopoverDelegate {
    static let shared = MenuBarItem()

    private var item: NSStatusItem?
    private var model: AppModel?
    private var changes: AnyCancellable?
    private let popover = NSPopover()
    private var closedAt = Date.distantPast

    func install(model: AppModel) {
        self.model = model
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.target = self
        item.button?.action = #selector(toggle)
        item.button?.sendAction(on: [.leftMouseDown, .rightMouseDown])
        self.item = item
        popover.behavior = .transient
        popover.delegate = self
        updateIcon()
        // Sent before the change, so the new value is read one turn later.
        changes = model.objectWillChange.receive(on: DispatchQueue.main).sink { [weak self] in
            MainActor.assumeIsolated { self?.updateIcon() }
        }
    }

    func open() {
        guard let button = item?.button, let model, !popover.isShown else { return }
        let content = NSHostingController(rootView: PopoverView().environmentObject(model))
        content.sizingOptions = .preferredContentSize
        popover.contentViewController = content
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
        button.highlight(true)
    }

    /// The end of the setup guide. Waits for its window and Dock icon to go away, or the menu would close again.
    func openAfterSetup() {
        WindowPresenter.shared.close(.setup)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { self.open() }
    }

    func close() {
        if popover.isShown { popover.performClose(nil) }
    }

    @objc private func toggle() {
        if popover.isShown {
            close()
        } else if Date().timeIntervalSince(closedAt) > 0.3 {
            // A click on the shield already closed the menu by itself. Without this it would open again at once.
            open()
        }
    }

    func popoverWillClose(_ notification: Notification) {
        closedAt = Date()
    }

    func popoverDidClose(_ notification: Notification) {
        item?.button?.highlight(false)
        // Let go of the view, so it stops refreshing while nobody looks at it.
        popover.contentViewController = nil
    }

    private func updateIcon() {
        guard let model else { return }
        item?.button?.image = NSImage(
            systemSymbolName: model.protection.symbol, accessibilityDescription: "Ruzzhound: \(model.protection.title)")
    }
}
