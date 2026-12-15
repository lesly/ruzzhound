import Foundation
import RuzzhoundCore

/// Talks to the extension over XPC. Each call uses its own short connection, so there is no stale state to repair.
enum FilterClient {
    struct NoAnswer: LocalizedError {
        var errorDescription: String? { "The network filter is not answering." }
    }

    static func status() async throws -> FilterStatus {
        try JSONDecoder().decode(FilterStatus.self, from: await call { $0.status(reply: $1) })
    }

    static func events() async throws -> [BlockedEvent] {
        try JSONDecoder().decode([BlockedEvent].self, from: await call { $0.log(reply: $1) })
    }

    static func set(_ policy: Policy) async throws {
        let data = try JSONEncoder().encode(policy)
        try check(await call { $0.setPolicy(data, reply: $1) })
    }

    static func updateDatabase() async throws {
        try check(await call(timeout: 120) { $0.updateDatabase(reply: $1) })
    }

    static func clearLog() async throws {
        let _: Bool = try await call { service, reply in service.clearLog { reply(true) } }
    }

    static func eraseData() async throws {
        let _: Bool = try await call { service, reply in service.eraseData { reply(true) } }
    }

    private static func check(_ failure: String?) throws {
        if let failure { throw DatabaseUpdater.Failure(failure) }
    }

    private static func call<Value>(
        timeout: TimeInterval = 5, _ body: @escaping (FilterControl, @escaping (Value) -> Void) -> Void
    ) async throws -> Value {
        let connection = NSXPCConnection(machServiceName: Identity.machService, options: .privileged)
        connection.remoteObjectInterface = NSXPCInterface(with: FilterControl.self)
        connection.setCodeSigningRequirement(Identity.requirement(for: Identity.filterID))
        connection.resume()
        defer { connection.invalidate() }

        return try await withCheckedThrowingContinuation { continuation in
            let once = Once(continuation)
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout) { once.resume(.failure(NoAnswer())) }
            let proxy = connection.remoteObjectProxyWithErrorHandler { _ in once.resume(.failure(NoAnswer())) }
            guard let service = proxy as? FilterControl else { return once.resume(.failure(NoAnswer())) }
            body(service) { once.resume(.success($0)) }
        }
    }

    /// A reply, an error and the timeout can race. Only the first one counts.
    private final class Once<Value>: @unchecked Sendable {
        private let lock = NSLock()
        private var continuation: CheckedContinuation<Value, Error>?

        init(_ continuation: CheckedContinuation<Value, Error>) { self.continuation = continuation }

        func resume(_ result: Result<Value, Error>) {
            lock.lock()
            let waiting = continuation
            continuation = nil
            lock.unlock()
            waiting?.resume(with: result)
        }
    }
}
