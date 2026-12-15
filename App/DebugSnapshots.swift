#if DEBUG
import AppKit
import RuzzhoundCore
import SwiftUI
import UserNotifications

/// Draws every view with made-up data into PNG files, in light and dark, without opening a window.
@MainActor
enum DebugSnapshots {
    static func write(to folder: String) async throws {
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        let states: [(String, Protection)] = [
            ("active", .active), ("paused", .paused), ("permission", .permissionRequired),
            ("problem", .problem("The network filter is not answering.")),
        ]
        for (name, protection) in states {
            let model = AppModel(sample: protection)
            try await snapshot(PopoverView().environmentObject(model), "\(folder)/popover-\(name)")
        }
        let model = AppModel(sample: .active)
        let steps: [(String, SetupGuide.Step)] = [
            ("1-welcome", .welcome), ("2-settings", .systemSettings), ("3-allow", .allowFilter), ("4-checking", .checking),
            ("5-done", .done), ("failed", .failed), ("move", .move),
        ]
        for (name, step) in steps {
            try await snapshot(SetupGuide(fixedStep: step).environmentObject(model), "\(folder)/setup-\(name)")
        }
        for (name, step) in [("settings", SetupGuide.Step.systemSettings), ("allow", .allowFilter)] {
            try await snapshot(SetupGuide(fixedStep: step, fixedCard: true).environmentObject(model), "\(folder)/card-\(name)")
        }
        // Where the card goes: a 1470 x 956 laptop, with System Settings in the middle, at the left and at the right.
        let area = CGRect(x: 0, y: 0, width: 1470, height: 920)
        for x in [365.0, 20, 710] {
            let settings = CGRect(x: x, y: 150, width: 740, height: 697)
            let card = SetupWindow.cardFrame(beside: settings, in: area)
            print("Settings at \(Int(x)): card x \(Int(card.minX)) to \(Int(card.maxX)), overlap \(Int(card.intersection(settings).width))")
        }
        print("Other filters running:", OtherFilter.running().map(\.name))
        let blocked = AppModel(sample: .problem("The network filter does not see any connections."), blockers: OtherFilter.running())
        try await snapshot(SetupGuide(fixedStep: .failed).environmentObject(blocked), "\(folder)/setup-blocked")
        let caught = AppModel(sample: .active, blockers: OtherFilter.running())
        try await snapshot(SetupGuide(fixedStep: .done).environmentObject(caught), "\(folder)/setup-caught")
        // The pointer on its first target, and the second one.
        for (moment, delay) in [("a", 1.45), ("b", 3.2)] {
            try await snapshot(
                SetupGuide(fixedStep: .systemSettings).environmentObject(model), "\(folder)/demo-settings-\(moment)", after: delay)
        }
        try await snapshot(SetupGuide(fixedStep: .allowFilter).environmentObject(model), "\(folder)/demo-allow", after: 1.45)
        let icon = NSWorkspace.shared.icon(forFile: "/System/Applications/Maps.app")
        if let image = Notifier.pngFile(of: icon) {
            _ = try UNNotificationAttachment(identifier: "app", url: image)  // proves that macOS accepts the picture
            print("Notification picture accepted")
        }
        try await snapshot(LogView().environmentObject(model).frame(width: 820, height: 340), "\(folder)/log")
        try await snapshot(SettingsView().environmentObject(model), "\(folder)/settings")
    }

    private static func snapshot(_ view: some View, _ path: String, after delay: Double = 1.5) async throws {
        for (suffix, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            let host = NSHostingView(rootView: view.background(Color.canvas))
            let window = NSWindow(
                contentRect: CGRect(origin: CGPoint(x: -10_000, y: -10_000), size: host.fittingSize), styleMask: .borderless,
                backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: appearance)
            window.contentView = host
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .seconds(delay))
            guard let image = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { continue }
            host.cacheDisplay(in: host.bounds, to: image)
            try image.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(path)-\(suffix).png"))
        }
    }
}
#endif
