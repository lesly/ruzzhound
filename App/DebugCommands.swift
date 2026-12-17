#if DEBUG
import AppKit
import RuzzhoundCore

/// Test switches for scripts/integration-test.sh. Not part of release builds.
@MainActor
enum DebugCommands {
    static func runIfAsked(model: AppModel) -> Bool {
        let arguments = CommandLine.arguments.dropFirst()
        guard let command = arguments.first, command.hasPrefix("--debug-") else { return false }
        Task {
            do {
                try await run(command, Array(arguments.dropFirst()), model)
                exit(0)
            } catch {
                print("FAILED: \(error)")
                exit(1)
            }
        }
        return true
    }

    private static func openMenu(_ file: String?, _ model: AppModel) async throws {
        try await Task.sleep(for: .seconds(1))
        await model.start()
        WindowPresenter.shared.show(.setup, model: model)
        try await Task.sleep(for: .seconds(2))
        MenuBarItem.shared.openAfterSetup()
        for _ in 0..<12 {
            try await Task.sleep(for: .milliseconds(250))
            print("menu:", NSApp.windows.contains { $0.isVisible && $0.className.contains("Popover") }, "active:", NSApp.isActive,
                "front:", NSWorkspace.shared.frontmostApplication?.localizedName ?? "")
        }
        for window in NSApp.windows { print("window", window.className, window.frame, "visible:", window.isVisible) }
        if let file { try screenshot(to: file + "-menu.png") }
    }

    private static func firstScrollView(in view: NSView?) -> NSScrollView? {
        guard let view else { return nil }
        return view as? NSScrollView ?? view.subviews.lazy.compactMap { firstScrollView(in: $0) }.first
    }

    private static func screenshot(to file: String) throws {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        task.arguments = ["-x", file]
        try task.run()
        task.waitUntilExit()
    }

    private static func run(_ command: String, _ arguments: [String], _ model: AppModel) async throws {
        setvbuf(stdout, nil, _IONBF, 0)
        switch command {
        case "--debug-install":
            try await ExtensionInstaller.install { print("Waiting for approval in System Settings") }
            print("Extension installed")
        case "--debug-enable": try await FilterConfiguration.setEnabled(true); print("Filter enabled")
        case "--debug-pause": try await FilterConfiguration.setEnabled(false); print("Filter paused")
        case "--debug-countries":
            let codes = arguments.first?.split(separator: ",").compactMap { Country(rawValue: String($0)) } ?? []
            var policy = try await FilterClient.status().policy
            policy.countries = Set(codes)
            try await FilterClient.set(policy)
            print("Blocking: \(codes.map(\.rawValue))")
        case "--debug-propaganda":
            var policy = try await FilterClient.status().policy
            policy.blocksPropaganda = arguments.first == "on"
            try await FilterClient.set(policy)
            print("Propaganda sites blocked:", policy.blocksPropaganda)
        case "--debug-update": try await FilterClient.updateDatabase(); print("Lists updated")
        case "--debug-clear": try await FilterClient.clearLog(); print("Log cleared")
        case "--debug-log":
            for event in try await FilterClient.events() {
                print(event.date.formatted(.iso8601), event.kind.rawValue, event.app ?? "-", event.destination, event.address,
                      event.country?.rawValue ?? event.network ?? "app", event.transportName, event.port.map(String.init) ?? "-", "|", event.purpose, "|", event.outcome, "x\(event.count)")
            }
        case "--debug-snapshots": try await DebugSnapshots.write(to: arguments.first ?? "snapshots")
        case "--debug-check":
            let start = Date()
            let result = await MacCheck.run { _ in }
            for finding in result.findings { print(finding.name, finding.reasons) }
            print("\(result.checked) apps, certificates: \(result.certificates), \(String(format: "%.1f", Date().timeIntervalSince(start))) s")
        case "--debug-erase": try await FilterClient.clearLog(); try await FilterClient.eraseData(); print("Data erased")
        case "--debug-guide":
            // Plays the guide next to the real System Settings, without touching the filter, and prints what happens.
            let start = Date()
            func report(_ moment: String, _ seconds: Double) async throws {
                var last = ""
                for _ in 0..<Int(seconds * 5) {
                    try await Task.sleep(for: .milliseconds(200))
                    let guide = NSApp.windows.first { $0.isVisible && $0.level == .floating }?.frame ?? .zero
                    let settings = SetupWindow.systemSettingsFrame()
                    let overlap = settings.map { guide.intersection($0) } ?? .null
                    let now = "\(moment) | \(SetupWindow.shared.phase) | guide \(Int(guide.minX)),\(Int(guide.minY)) \(Int(guide.width))x\(Int(guide.height)) | settings \(settings.map { "\(Int($0.minX)),\(Int($0.minY))" } ?? "none") | overlap \(overlap.isNull ? 0 : Int(overlap.width))"
                    if now != last { print(String(format: "%5.1fs", Date().timeIntervalSince(start)), now) }
                    last = now
                }
            }
            WindowPresenter.shared.show(.setup, model: model)
            try await report("welcome", 2)
            SetupWindow.shared.begin()
            model.pretend(.systemSettings)
            try await report("switch", 25)
            SetupWindow.shared.openSettings(SetupGuide().settingsURL)
            try await report("list again", 3)
            WindowPresenter.shared.close(.setup)
            try await Task.sleep(for: .seconds(1))
            WindowPresenter.shared.show(.setup, model: model)
            try await report("reopened", 8)
            if let file = arguments.first { try screenshot(to: file) }
            model.pretend(.allowFilter)
            try await report("allow", 2)
            model.pretend(.checking)
            try await report("checking", 4)
            WindowPresenter.shared.close(.setup)
            try await openMenu(arguments.first, model)
        case "--debug-menu": try await openMenu(arguments.first, model)
        case "--debug-banner":
            let event = DebugSnapshots.sampleEvents[3]
            BannerPresenter.shared.show(.init(
                icon: event.appIcon, title: "Weather Bar was blocked",
                message: "Tried to reach ads.weatherbar.example in Russia. Nothing was sent."))
            try await Task.sleep(for: .seconds(2))
            if let file = arguments.first { try screenshot(to: file) }
            try await Task.sleep(for: .seconds(7))
        case "--debug-warning":
            // Shows a warning, clicks it as a person would, then checks that the menu opened.
            BannerPresenter.shared.show(.init(title: "Ruzzhound needs your attention", message: "This is only a test.", staysOpen: true))
            try await Task.sleep(for: .seconds(1))
            guard let panel = NSApp.windows.first(where: { $0.isVisible && $0.level == .statusBar && $0 is NSPanel }) else { print("no banner"); return }
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                if let event = NSEvent.mouseEvent(
                    with: type, location: CGPoint(x: 220, y: 58), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) {
                    NSApp.postEvent(event, atStart: false)
                }
                try await Task.sleep(for: .milliseconds(80))
            }
            try await Task.sleep(for: .seconds(2))
            print("menu open:", NSApp.windows.contains { $0.isVisible && $0.className.contains("Popover") }, "banner gone:", !panel.isVisible)
        case "--debug-live-log":
            // A long log that keeps growing while its window is open, scrolled, closed and opened again.
            let sample = AppModel(sample: .active)
            var rows: [BlockedEvent] = []
            func add(_ count: Int) {
                for _ in 0..<count {
                    var event = DebugSnapshots.sampleEvents[rows.count % 5]
                    event.id = rows.count + 1
                    event.date = Date()
                    rows.append(event)
                }
                sample.pretend(rows)
            }
            add(400)
            for round in 1...3 {
                WindowPresenter.shared.show(.log, model: sample)
                try await Task.sleep(for: .seconds(1))
                let window = NSApp.windows.first { $0.isVisible && $0.title == WindowPresenter.Kind.log.rawValue }
                guard let list = firstScrollView(in: window?.contentView) else { print("no list"); return }
                for step in 1...12 {
                    add(1)
                    list.contentView.scroll(to: CGPoint(x: 0, y: step % 3 == 0 ? 0 : step * 1_400))
                    list.reflectScrolledClipView(list.contentView)
                    try await Task.sleep(for: .milliseconds(150))
                }
                print("round \(round): open ok, height of the rows:", Int(list.documentView?.frame.height ?? 0))
                // Closed with its button, as a person does, so the presenter still holds the window.
                window?.performClose(nil)
                for _ in 1...6 {
                    add(1)
                    try await Task.sleep(for: .milliseconds(150))
                }
                print("round \(round): closed ok")
            }
        case "--debug-click":
            // Clicks the first app in the log, as a person would, then checks that a first block is announced.
            let sample = AppModel(sample: .active)
            WindowPresenter.shared.show(.log, model: sample)
            try await Task.sleep(for: .seconds(2))
            guard let window = NSApp.windows.first(where: { $0.title == WindowPresenter.Kind.log.rawValue }),
                  let list = firstScrollView(in: window.contentView) else { print("no list"); return }
            print("log window", window.frame, "screen", window.screen?.visibleFrame ?? .zero, "list", list.frame)
            // The app in the first row.
            let area = list.convert(list.bounds, to: nil)
            let point = CGPoint(x: area.minX + 210, y: area.maxY - 23)
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                if let event = NSEvent.mouseEvent(
                    with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) {
                    NSApp.postEvent(event, atStart: false)
                }
                try await Task.sleep(for: .milliseconds(80))
            }
            try await Task.sleep(for: .seconds(3))
            print("front after the click:", NSWorkspace.shared.frontmostApplication?.localizedName ?? "")
            let notifier = Notifier()
            var event = DebugSnapshots.sampleEvents[3]
            notifier.announceNew([])
            event.date = Date()
            notifier.announceNew([event])
            try await Task.sleep(for: .seconds(1))
            print("first block announced:", NSApp.windows.contains { $0.isVisible && $0.level == .statusBar && $0 is NSPanel })
            try await Task.sleep(for: .seconds(3))
        case "--debug-identity":
            // Shows what a report about an installed app would hold. Sends nothing.
            for path in arguments {
                let event = BlockedEvent(kind: .connection, app: "x", appPath: path, address: "192.0.2.1", country: .russia, transport: 6)
                do { print(path, try await AppReporter.report(for: event)) } catch { print(path, "no report:", error.localizedDescription) }
            }
        case "--debug-unblock", "--debug-block":
            var policy = try await FilterClient.status().policy
            for site in arguments { policy.setUnblocked(site, command == "--debug-unblock") }
            try await FilterClient.set(policy)
            print("Unblocked:", policy.unblocked.sorted())
        case "--debug-block-app", "--debug-allow-app":
            var policy = try await FilterClient.status().policy
            for path in arguments {
                guard let app = BlockedApp(path: path) else { print(path, "cannot be blocked"); continue }
                policy.setBlocked(app, command == "--debug-block-app")
            }
            try await FilterClient.set(policy)
            print("Blocked apps:", policy.blockedApps.map { "\($0.name) (\($0.key))" }.sorted())
        case "--debug-protection":
            await model.refresh()
            print(model.protection)
        default:
            print(try await ExtensionInstaller.state())
            print("enabled:", try await FilterConfiguration.isEnabled())
            print(try await FilterClient.status())
        }
    }
}
#endif
