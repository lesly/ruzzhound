#if DEBUG
import AppKit
import RuzzhoundCore
import SwiftUI

/// Draws every view with made-up data into PNG files, in light and dark, without opening a window.
@MainActor
enum DebugSnapshots {
    static func write(to folder: String) throws {
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        let states: [(String, Protection)] = [
            ("active", .active), ("paused", .paused), ("permission", .permissionRequired),
            ("problem", .problem("The network filter is not answering.")),
        ]
        for (name, protection) in states {
            let model = AppModel(sample: protection)
            try snapshot(PopoverView().environmentObject(model), "\(folder)/popover-\(name)")
            try snapshot(SetupView().environmentObject(model), "\(folder)/setup-\(name)")
        }
        let model = AppModel(sample: .active)
        try snapshot(LogView().environmentObject(model).frame(width: 820, height: 340), "\(folder)/log")
        try snapshot(SettingsView().environmentObject(model), "\(folder)/settings")
    }

    private static func snapshot(_ view: some View, _ path: String) throws {
        for (suffix, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            let host = NSHostingView(rootView: view.background(Color.canvas))
            let window = NSWindow(
                contentRect: CGRect(origin: CGPoint(x: -10_000, y: -10_000), size: host.fittingSize), styleMask: .borderless,
                backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: appearance)
            window.contentView = host
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date() + 1.2)
            guard let image = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { continue }
            host.cacheDisplay(in: host.bounds, to: image)
            try image.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(path)-\(suffix).png"))
        }
    }
}
#endif
