import AppKit
import SwiftUI

/// Keeps the setup guide visible without getting in the way. While macOS asks its questions, the guide is a small card
/// beside the place where they appear. It watches which windows open and close, so it knows what to show next.
/// Only window positions are read, which needs no permission. Nothing inside a window is ever read.
@MainActor
final class SetupWindow: NSObject, ObservableObject, NSWindowDelegate {
    /// What the card shows while macOS waits for the switch in System Settings.
    enum Phase { case message, opening, list, closed }

    static let shared = SetupWindow()
    static let fullSize = CGSize(width: 520, height: 600)
    static let cardSize = CGSize(width: 300, height: 440)

    @Published private(set) var isCard = false
    @Published private(set) var phase = Phase.message

    private weak var window: NSWindow?
    private var work: Task<Void, Never>?
    private var knownWindows: Set<Int> = []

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
        work?.cancel()
        NSApp.setActivationPolicy(.accessory)
    }

    // MARK: Steps

    /// Called right before macOS is asked to install the filter.
    func begin() {
        knownWindows = Set(Self.otherWindows().map(\.id))
        phase = .message
        warmUpSettings()
    }

    /// macOS shows a message, then the switch in System Settings. Opens the list by itself once the message is gone.
    func guideToSwitch(isReopened: Bool, openList: @escaping () -> Void) {
        work?.cancel()
        work = Task { [weak self] in
            await self?.layOut(card: true)
            await self?.waitForMessage(mayStillCome: !isReopened)
            guard !Task.isCancelled else { return }
            openList()
            await self?.followSettings()
        }
    }

    /// Stays a card, because macOS puts its last question in the middle of the screen.
    func stayAside() {
        work?.cancel()
        work = Task { await layOut(card: true, beside: Self.systemSettingsFrame()) }
    }

    func expand() {
        work?.cancel()
        work = Task { await layOut(card: false) }
    }

    func openSettings(_ page: URL) {
        phase = .opening
        NSWorkspace.shared.open(page)
        // Started hidden by warmUpSettings(), it would stay hidden.
        Self.settingsApp()?.unhide()
        Self.settingsApp()?.activate()
    }

    /// Nothing is left to do in System Settings, so it closes.
    func closeSettings() { Self.settingsApp()?.terminate() }

    // MARK: Watching

    /// Returns when the message has been answered, or after a few seconds if macOS does not show one.
    private func waitForMessage(mayStillCome: Bool) async {
        var message: Int?
        for _ in 0..<(mayStillCome ? 20 : 1) where message == nil {
            message = Self.otherWindows().first { !knownWindows.contains($0.id) && Self.looksLikeMessage($0) }?.id
            if message == nil { try? await Task.sleep(for: .milliseconds(200)) }
            if Task.isCancelled { return }
        }
        while let id = message, Self.otherWindows().contains(where: { $0.id == id }), !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(200))
        }
    }

    /// Stays beside System Settings, and offers a way back when that window or the list in it is closed.
    private func followSettings() async {
        var last: CGRect?
        var hasSeenList = false
        while !Task.isCancelled {
            let settings = Self.systemSettingsFrame()
            let showsList = Self.settingsWindows().count > 1
            if phase == .opening { hasSeenList = false }
            if showsList { hasSeenList = true }
            let now: Phase = if settings == nil {
                phase == .opening ? .opening : .closed
            } else {
                hasSeenList && !showsList ? .closed : .list
            }
            if now != phase { phase = now }
            if let settings, settings != last { await layOut(card: true, beside: settings) }
            last = settings
            try? await Task.sleep(for: .milliseconds(300))
        }
    }

    /// System Settings can take 15 seconds to start. Starting it hidden while the user reads saves most of that.
    private func warmUpSettings() {
        guard Self.settingsApp() == nil,
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.settingsID) else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        configuration.hides = true
        configuration.addsToRecentItems = false
        NSWorkspace.shared.openApplication(at: url, configuration: configuration)
    }

    // MARK: Layout

    private func layOut(card: Bool, beside settings: CGRect? = nil) async {
        guard let window else { return }
        let screen = settings.flatMap { frame in NSScreen.screens.first { $0.frame.intersects(frame) } } ?? window.screen
        guard let area = screen?.visibleFrame else { return }
        let size = Self.fullSize
        let center = CGRect(x: area.midX - size.width / 2, y: area.midY - size.height / 2, width: size.width, height: size.height)
        let target = card ? Self.cardFrame(beside: settings, in: area) : center
        if card == isCard {
            if card, window.frame != target { window.setFrame(target, display: true, animate: !Self.reducesMotion) }
        } else {
            // Changing shape while moving looks messy, so the window fades out, changes, and fades in again.
            await fade(window, to: 0)
            isCard = card
            window.setFrame(target, display: true)
            await fade(window, to: 1)
        }
        window.orderFrontRegardless()
    }

    private func fade(_ window: NSWindow, to alpha: CGFloat) async {
        await NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.16
            window.animator().alphaValue = alpha
        }
    }

    /// Takes the side with more room. Before System Settings is open, it expects that window in the middle.
    static func cardFrame(beside settings: CGRect?, in area: CGRect) -> CGRect {
        let size = cardSize
        let gap: CGFloat = 12
        let settings = settings ?? CGRect(x: area.midX - 370, y: area.midY - 350, width: 740, height: 700)
        let goesRight = area.maxX - settings.maxX >= settings.minX - area.minX
        let x = goesRight
            ? min(settings.maxX + gap, area.maxX - size.width - gap)
            : max(settings.minX - gap - size.width, area.minX + gap)
        let y = min(max(settings.midY - size.height / 2, area.minY + gap), area.maxY - size.height - gap)
        return CGRect(origin: CGPoint(x: x, y: y), size: size)
    }

    private static var reducesMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    // MARK: Other windows

    private struct OtherWindow {
        let id: Int
        let app: String
        let frame: CGRect
    }

    private static let settingsID = "com.apple.systempreferences"

    private static func settingsApp() -> NSRunningApplication? {
        NSRunningApplication.runningApplications(withBundleIdentifier: settingsID).first { !$0.isTerminated }
    }

    private static func otherWindows() -> [OtherWindow] {
        guard let primary = NSScreen.screens.first,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] else { return [] }
        return list.compactMap { window in
            guard let id = window[kCGWindowNumber as String] as? Int,
                  let pid = window[kCGWindowOwnerPID as String] as? pid_t, pid != getpid(),
                  let bounds = window[kCGWindowBounds as String] as? NSDictionary,
                  var frame = CGRect(dictionaryRepresentation: bounds) else { return nil }
            // This list counts from the top of the screen, windows count from the bottom.
            frame.origin.y = primary.frame.maxY - frame.maxY
            return OtherWindow(id: id, app: NSRunningApplication(processIdentifier: pid)?.bundleIdentifier ?? "", frame: frame)
        }
    }

    /// macOS's own messages are small windows near the middle of the screen.
    private static func looksLikeMessage(_ window: OtherWindow) -> Bool {
        guard window.app.isEmpty || window.app.hasPrefix("com.apple."), window.app != settingsID,
              let screen = NSScreen.screens.first(where: { $0.frame.intersects(window.frame) }) else { return false }
        return (200...560).contains(window.frame.width) && (120...560).contains(window.frame.height)
            && abs(window.frame.midX - screen.frame.midX) < 120
    }

    /// The list is a smaller sheet on top, so the largest window is the one to stay clear of.
    static func systemSettingsFrame() -> CGRect? {
        settingsWindows().max { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }?.frame
    }

    private static func settingsWindows() -> [OtherWindow] {
        otherWindows().filter { $0.app == settingsID && $0.frame.width > 300 }
    }
}
