import Foundation
import RuzzhoundCore

/// Answers the Ruzzhound app over XPC. macOS drops any peer that is not the Ruzzhound app signed by the same team.
final class ControlService: NSObject, NSXPCListenerDelegate, FilterControl {
    private let listener = NSXPCListener(machServiceName: Identity.machService)
    private let engine = FilterEngine.shared

    func start() {
        listener.setConnectionCodeSigningRequirement(Identity.requirement(for: Identity.appID))
        listener.delegate = self
        listener.resume()
    }

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        connection.exportedInterface = NSXPCInterface(with: FilterControl.self)
        connection.exportedObject = self
        connection.resume()
        return true
    }

    func status(reply: @escaping (Data) -> Void) {
        reply((try? JSONEncoder().encode(engine.status)) ?? Data())
    }

    func setPolicy(_ policy: Data, reply: @escaping (String?) -> Void) {
        do {
            try engine.set(JSONDecoder().decode(Policy.self, from: policy))
            reply(nil)
        } catch {
            reply(error.localizedDescription)
        }
    }

    func updateDatabase(reply: @escaping (String?) -> Void) {
        Task { reply(await engine.updateDatabase()) }
    }

    func log(reply: @escaping (Data) -> Void) {
        reply((try? JSONEncoder().encode(caller.map(engine.events) ?? [])) ?? Data())
    }

    func clearLog(reply: @escaping () -> Void) {
        if let caller { engine.clearLog(for: caller) }
        reply()
    }

    /// The account of the person who uses the app that is calling, as macOS reports it.
    private var caller: UInt32? { NSXPCConnection.current()?.effectiveUserIdentifier }

    func eraseData(reply: @escaping () -> Void) {
        engine.eraseData()
        reply()
    }
}
