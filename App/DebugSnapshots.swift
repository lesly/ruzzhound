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
