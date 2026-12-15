#if DEBUG
import Foundation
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
                print(event.date.formatted(.iso8601), event.kind.rawValue, event.app ?? "-", event.address,
                      event.country.rawValue, event.transportName, event.port.map(String.init) ?? "-", "x\(event.count)")
            }
        case "--debug-snapshots": try await DebugSnapshots.write(to: arguments.first ?? "snapshots")
        case "--debug-erase": try await FilterClient.eraseData(); print("Data erased, extension quits")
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
