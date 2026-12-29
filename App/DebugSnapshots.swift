#if DEBUG
import AppKit
import RuzzhoundCore
import SwiftUI

/// Draws every view with made-up data into PNG files, in light and dark, without opening a window.
@MainActor
enum DebugSnapshots {
    /// Invented apps and sites (reserved names and addresses), because these pictures are shown in public.
    static let sampleEvents: [BlockedEvent] = {
        let now = Date()
        @MainActor func event(
            _ id: Int, _ minutes: Double, _ app: String?, _ color: NSColor, _ host: String?, _ address: String, port: UInt16?,
            transport: UInt8 = 6, data: Bool? = nil, count: Int = 1, network: String? = nil
        ) -> BlockedEvent {
            var event = BlockedEvent(
                id: id, kind: data == nil ? .connection : .packet, date: now - minutes * 60, app: app,
                appPath: app.flatMap { fakeApp($0, color) }, host: host, address: address,
                country: network != nil ? nil : id == 2 ? .belarus : .russia, network: network, transport: transport, port: port, carriedData: data)
            event.count = count
            return event
        }
        return [
            event(1, 214, "Wallpaper Box", .systemTeal, "img.wallpaperbox.example", "203.0.113.40", port: 443, count: 3),
            event(2, 126, "Free PDF Tool", .systemOrange, "update.freepdf.example", "198.51.100.7", port: 443),
            event(3, 95, nil, .gray, nil, "203.0.113.9", port: 443, data: true, count: 6),
            event(4, 41, "Weather Bar", .systemBlue, "ads.weatherbar.example", "203.0.113.77", port: 80, count: 14),
            event(6, 9, "Example Browser", .systemIndigo, "france.pravda.example", "203.0.113.5", port: 443, network: "Pravda network"),
            event(7, 2, nil, .gray, nil, "203.0.113.21", port: 443, data: false),
            event(5, 2, "Photo Filters", .systemPurple, "stats.photofilters.example", "203.0.113.21", port: 443, count: 2),
        ]
    }()

    /// An empty folder named like an app, with a drawn icon, so the real icon lookup is used.
    private static func fakeApp(_ name: String, _ color: NSColor) -> String? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ruzzhound-samples/\(name).app")
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        let icon = NSImage(size: CGSize(width: 256, height: 256), flipped: false) { _ in
            color.setFill()
            NSBezierPath(roundedRect: CGRect(x: 20, y: 20, width: 216, height: 216), xRadius: 50, yRadius: 50).fill()
            let letter = NSAttributedString(string: String(name.prefix(1)), attributes: [
                .font: NSFont.systemFont(ofSize: 130, weight: .bold), .foregroundColor: NSColor.white])
            letter.draw(at: CGPoint(x: 128 - letter.size().width / 2, y: 128 - letter.size().height / 2))
            return true
        }
        NSWorkspace.shared.setIcon(icon, forFile: url.path)
        return url.path
    }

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
        for (name, isDownloaded, canCheck) in [("update", false, true), ("update-busy", false, false), ("update-ready", true, false)] {
            AppUpdater.shared.show(sample: "1.2.1", isDownloaded: isDownloaded, canCheck: canCheck)
            try await snapshot(PopoverView().environmentObject(AppModel(sample: .active)), "\(folder)/popover-\(name)")
        }
        AppUpdater.shared.show(sample: nil)
        let model = AppModel(sample: .active)
        let steps: [(String, SetupGuide.Step)] = [
            ("1-welcome", .welcome), ("4-checking", .checking), ("5-done", .done), ("failed", .failed), ("move", .move),
        ]
        for (name, step) in steps {
            try await snapshot(SetupGuide(fixedStep: step).environmentObject(model), "\(folder)/setup-\(name)")
        }
        for (name, phase) in [("message", SetupWindow.Phase.message), ("opening", .opening), ("list", .list), ("closed", .closed)] {
            try await snapshot(
                SetupGuide(fixedStep: .systemSettings, fixedPhase: phase).environmentObject(model), "\(folder)/card-\(name)")
        }
        try await snapshot(SetupGuide(fixedStep: .allowFilter).environmentObject(model), "\(folder)/card-allow")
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
        let old = AppModel(sample: .problem(Protection.oldLists))
        try await snapshot(SetupGuide(fixedStep: .failed).environmentObject(old), "\(folder)/setup-old-lists")
        let caught = AppModel(sample: .active, blockers: OtherFilter.running())
        try await snapshot(SetupGuide(fixedStep: .done).environmentObject(caught), "\(folder)/setup-caught")
        let sample = AppReport(
            app: "Weather Bar", bundle: "com.example.weatherbar", developer: "Example Ltd", team: "ABCDE12345", country: .russia)!
        try await snapshot(ReportView(event: sampleEvents[3], stage: .ready(sample)), "\(folder)/report")
        try await snapshot(ReportView(event: sampleEvents[3], stage: .sent), "\(folder)/report-sent")
        for tab in SettingsView.Tab.allCases { try await snapshot(SettingsView(tab: tab).environmentObject(model), "\(folder)/settings-\(tab.rawValue.lowercased())") }
        try await logWindow(model, "\(folder)/log", height: 420)
        let findings = [
            MacCheck.Finding(file: URL(fileURLWithPath: sampleEvents[3].appPath ?? ""), reasons: ["Contains AppMetrica, statistics by Yandex"]),
            MacCheck.Finding(file: URL(fileURLWithPath: sampleEvents[0].appPath ?? ""), reasons: ["Made by Example Ltd", "Contains Yandex Ads"]),
        ]
        for (name, stage) in [
            ("ready", MacCheckView.Stage.ready), ("clean", .done(.init(checked: 92))),
            ("found", .done(.init(findings: findings, certificates: ["Russian Trusted Root CA"], checked: 92))),
        ] {
            try await snapshot(MacCheckView(stage: stage).environmentObject(model), "\(folder)/check-\(name)")
        }
        let event = sampleEvents[3]
        try await snapshot(
            BannerView(banner: .init(
                icon: event.appIcon, title: "Weather Bar was blocked",
                message: "Tried to reach ads.weatherbar.example in Russia. Nothing was sent.")), "\(folder)/banner")
        try await snapshot(
            BannerView(banner: .init(
                title: "Ruzzhound needs your attention", message: "The network filter is not answering.", staysOpen: true)),
            "\(folder)/banner-warning")
    }

    /// Looks like the window someone is using, and stays off the screen, away from the pointer.
    private final class PictureWindow: NSWindow {
        override var isKeyWindow: Bool { true }
        override var isMainWindow: Bool { true }
        override func constrainFrameRect(_ frame: NSRect, to screen: NSScreen?) -> NSRect { frame }
    }

    /// The log with its title bar, because the tabs and the search field are up there.
    private static func logWindow(_ model: AppModel, _ path: String, height: CGFloat) async throws {
        for (suffix, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            let toolbar = LogToolbar()
            let host = NSHostingController(rootView: LogView(filter: toolbar.filter).environmentObject(model))
            host.sizingOptions = []
            let window = PictureWindow(contentViewController: host)
            window.title = WindowPresenter.Kind.log.rawValue
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            window.appearance = NSAppearance(named: appearance)
            toolbar.attach(to: window)
            window.setContentSize(CGSize(width: 1250, height: height))
            window.setFrameOrigin(CGPoint(x: -10_000, y: -10_000))
            window.orderFrontRegardless()
            try await Task.sleep(for: .seconds(1.5))
            if let frame = window.contentView?.superview, let image = frame.bitmapImageRepForCachingDisplay(in: frame.bounds) {
                frame.cacheDisplay(in: frame.bounds, to: image)
                try image.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(path)-\(suffix).png"))
            }
            window.close()
        }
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
