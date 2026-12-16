import Foundation
import RuzzhoundCore
import SystemExtensions

/// Asks macOS to install, inspect or remove the system extension.
@MainActor
enum ExtensionInstaller {
    struct State: Equatable {
        var isInstalled = false
        /// Also true when the user switched the extension off in System Settings.
        var isPresent = false
        var needsApproval = false
        var version: String?
    }

    static func state() async throws -> State {
        let found = try await run(.propertiesRequest(forExtensionWithIdentifier: Identity.filterID, queue: .main))
        let current = found.filter { !$0.isUninstalling }
        let enabled = current.first { $0.isEnabled }
        return State(
            isInstalled: enabled != nil, isPresent: !current.isEmpty, needsApproval: enabled == nil && current.contains { $0.isAwaitingUserApproval },
            version: enabled?.bundleVersion)
    }

    /// Returns once the extension is installed. While the user has to approve it, `onNeedsApproval` fires and this keeps waiting.
    static func install(onNeedsApproval: @escaping () -> Void) async throws {
        _ = try await run(
            .activationRequest(forExtensionWithIdentifier: Identity.filterID, queue: .main), onNeedsApproval)
    }

    static func uninstall() async throws {
        _ = try await run(.deactivationRequest(forExtensionWithIdentifier: Identity.filterID, queue: .main))
    }

    /// The user said no to the password question.
    static func isCancellation(_ error: Error) -> Bool {
        let code = (error as? OSSystemExtensionError)?.code
        return code == .requestCanceled || code == .authorizationRequired
    }

    struct NeedsRestart: LocalizedError {
        var errorDescription: String? { "Restart your Mac to finish." }
    }

    private static func run(
        _ request: OSSystemExtensionRequest, _ onNeedsApproval: @escaping () -> Void = {}
    ) async throws -> [OSSystemExtensionProperties] {
        let delegate = Delegate(onNeedsApproval: onNeedsApproval)
        return try await withCheckedThrowingContinuation { continuation in
            delegate.finish = { result in
                continuation.resume(with: result)
                delegate.finish = nil  // also breaks the cycle that keeps the delegate alive until now
            }
            request.delegate = delegate
            OSSystemExtensionManager.shared.submitRequest(request)
        }
    }

    private final class Delegate: NSObject, OSSystemExtensionRequestDelegate {
        var finish: ((Result<[OSSystemExtensionProperties], Error>) -> Void)?
        private let onNeedsApproval: () -> Void
        private var properties: [OSSystemExtensionProperties] = []

        init(onNeedsApproval: @escaping () -> Void) { self.onNeedsApproval = onNeedsApproval }

        func request(
            _ request: OSSystemExtensionRequest, actionForReplacingExtension existing: OSSystemExtensionProperties,
            withExtension ext: OSSystemExtensionProperties
        ) -> OSSystemExtensionRequest.ReplacementAction { .replace }

        func requestNeedsUserApproval(_ request: OSSystemExtensionRequest) { onNeedsApproval() }

        func request(_ request: OSSystemExtensionRequest, foundProperties properties: [OSSystemExtensionProperties]) {
            self.properties = properties
            finish?(.success(properties))
        }

        func request(
            _ request: OSSystemExtensionRequest, didFinishWithResult result: OSSystemExtensionRequest.Result
        ) {
            finish?(result == .willCompleteAfterReboot ? .failure(NeedsRestart()) : .success(properties))
        }

        func request(_ request: OSSystemExtensionRequest, didFailWithError error: Error) { finish?(.failure(error)) }
    }
}
