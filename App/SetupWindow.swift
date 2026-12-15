import AppKit
import SwiftUI

/// Keeps the setup guide visible without getting in the way. macOS shows its own messages and opens System Settings
/// during setup: the guide stays above them, and turns into a small card beside System Settings while that is open.
@MainActor
final class SetupWindow: NSObject, ObservableObject, NSWindowDelegate {
    enum Place {
        /// Large, in the middle of the screen.
        case center
        /// Large until System Settings shows up, then a card beside it.
        case besideSettings
        /// Always a card, to leave the middle of the screen free for a question from macOS.
        case card
    }

    static let shared = SetupWindow()
    static let fullSize = CGSize(width: 520, height: 690)
    static let cardSize = CGSize(width: 300, height: 394)

    @Published private(set) var isCard = false
    private weak var window: NSWindow?
    private var follow: Task<Void, Never>?

    /// The Dock icon stays only while the guide is open, so people can always find their way back to it.
    func prepare(_ window: NSWindow) {
        self.window = window
        isCard = false
        window.styleMask.insert(.fullSizeContentView)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.level = .floating
        window.delegate = self
        window.setContentSize(Self.fullSize)
        NSApp.setActivationPolicy(.regular)
    }

    func windowWillClose(_ notification: Notification) {
        follow?.cancel()
        NSApp.setActivationPolicy(.accessory)
    }

    func move(to place: Place) {
        follow?.cancel()
        if place == .center { return layOut(card: false, settings: nil) }
        follow = Task { [weak self] in
            var last: CGRect?
            var isFirst = true
            while !Task.isCancelled {
                let settings = Self.systemSettingsFrame()
                if isFirst || settings != last { self?.layOut(card: place == .card || settings != nil, settings: settings) }
                isFirst = false
                last = settings
                try? await Task.sleep(for: .milliseconds(400))
            }
        }
    }

    private func layOut(card: Bool, settings: CGRect?) {
        guard let window else { return }
        let wasCard = isCard
        isCard = card
        let screen = settings.flatMap { frame in NSScreen.screens.first { $0.frame.intersects(frame) } } ?? window.screen
        guard let area = screen?.visibleFrame else { return }
        let size = Self.fullSize
        let center = CGRect(x: area.midX - size.width / 2, y: area.midY - size.height / 2, width: size.width, height: size.height)
        // A large guide that the user dragged somewhere stays there.
        if card || wasCard {
            let isStill = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            window.setFrame(card ? Self.cardFrame(beside: settings, in: area) : center, display: true, animate: !isStill)
        }
        window.orderFrontRegardless()
    }

    /// Takes the side with more room. On a small screen the card overlaps only the outer edge of System Settings, away
    /// from the list in its middle.
    static func cardFrame(beside settings: CGRect?, in area: CGRect) -> CGRect {
        let size = cardSize
        let gap: CGFloat = 12
        var origin = CGPoint(x: area.maxX - size.width - gap, y: area.midY - size.height / 2)
        if let settings {
            let goesRight = area.maxX - settings.maxX >= settings.minX - area.minX
            origin.x = goesRight
                ? min(settings.maxX + gap, area.maxX - size.width - gap)
                : max(settings.minX - gap - size.width, area.minX + gap)
            origin.y = min(max(settings.midY - size.height / 2, area.minY + gap), area.maxY - size.height - gap)
        }
        return CGRect(origin: origin, size: size)
    }

    /// Only the position, which macOS gives out without any permission. Nothing inside the window is read.
    static func systemSettingsFrame() -> CGRect? {
        guard let primary = NSScreen.screens.first,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]]
        else { return nil }
        let frames = list.compactMap { window -> CGRect? in
            // Asking each window for its app, because a list of running apps can still hold one that just quit.
            guard let pid = window[kCGWindowOwnerPID as String] as? pid_t,
                  NSRunningApplication(processIdentifier: pid)?.bundleIdentifier == "com.apple.systempreferences",
                  let bounds = window[kCGWindowBounds as String] as? NSDictionary else { return nil }
            return CGRect(dictionaryRepresentation: bounds)
        }
        // The list is a smaller sheet on top, so the largest window is the one to stay clear of.
        guard var frame = frames.max(by: { $0.width * $0.height < $1.width * $1.height }), frame.width > 300 else { return nil }
        // This list counts from the top of the screen, windows count from the bottom.
        frame.origin.y = primary.frame.maxY - frame.maxY
        return frame
    }
}
