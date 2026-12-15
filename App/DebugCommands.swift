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
            try await FilterClient.set(Policy(countries: Set(codes)))
            print("Blocking: \(codes.map(\.rawValue))")
        case "--debug-update": try await FilterClient.updateDatabase(); print("Lists updated")
        case "--debug-clear": try await FilterClient.clearLog(); print("Log cleared")
        case "--debug-log":
            for event in try await FilterClient.events() {
                print(event.date.formatted(.iso8601), event.kind.rawValue, event.app ?? "-", event.destination, event.address,
                      event.country.rawValue, event.transportName, event.port.map(String.init) ?? "-", "|", event.purpose, "|", event.outcome, "x\(event.count)")
            }
        case "--debug-snapshots": try await DebugSnapshots.write(to: arguments.first ?? "snapshots")
        case "--debug-erase": try await FilterClient.eraseData(); print("Data erased, extension quits")
        case "--debug-guide":
            // Shows the real guide next to the real System Settings and prints where both end up.
            func report(_ moment: String) async throws {
                try await Task.sleep(for: .seconds(3))
                let guide = NSApp.windows.first { $0.isVisible && $0.level == .floating }?.frame ?? .zero
                let settings = SetupWindow.systemSettingsFrame()
                let overlap = settings.map { guide.intersection($0) } ?? .null
                print(moment, "| guide", guide, "| settings", settings ?? .zero, "| overlap", overlap.isNull ? 0 : overlap.width,
                      "| in front:", NSWorkspace.shared.frontmostApplication?.localizedName ?? "-")
            }
            WindowPresenter.shared.show(.setup, model: model)
            try await report("welcome")
            model.pretend(.systemSettings)
            try await report("step 2, before the button")
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.ExtensionsPreferences?extensionPointIdentifier=com.apple.system_extension.network_extension.extension-point")!)
            // A cold start of System Settings takes several seconds.
            for _ in 0..<40 where SetupWindow.systemSettingsFrame() == nil { try await Task.sleep(for: .milliseconds(500)) }
            try await report("step 2, System Settings open")
            if let folder = arguments.first { try screenshot(to: folder) }
            model.pretend(.allowFilter)
            try await report("step 3")
            model.pretend(.checking)
            try await report("step 4")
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
