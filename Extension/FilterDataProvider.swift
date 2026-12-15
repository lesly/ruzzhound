import RuzzhoundCore
import NetworkExtension

/// Sees every new outgoing TCP and UDP connection before it leaves the app, and before a VPN encrypts it.
final class FilterDataProvider: NEFilterDataProvider {
    override func startFilter(completionHandler: @escaping (Error?) -> Void) {
        let outgoing = NENetworkRule(
            remoteNetwork: nil, remotePrefix: 0, localNetwork: nil, localPrefix: 0, protocol: .any, direction: .outbound)
        let settings = NEFilterSettings(
            rules: [NEFilterRule(networkRule: outgoing, action: .filterData)], defaultAction: .allow)
        apply(settings) { error in
            FilterEngine.shared.setConnectionFilter(running: error == nil)
            FilterEngine.logger.notice("Connection filter start: \(String(describing: error), privacy: .public)")
            completionHandler(error)
        }
    }

    override func stopFilter(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
        FilterEngine.logger.notice("Connection filter stop, reason \(reason.rawValue, privacy: .public)")
        FilterEngine.shared.setConnectionFilter(running: false)
        FilterEngine.shared.saveNow()
        completionHandler()
    }

    override func handleNewFlow(_ flow: NEFilterFlow) -> NEFilterNewFlowVerdict {
        guard let flow = flow as? NEFilterSocketFlow, let endpoint = flow.remoteEndpoint as? NWHostEndpoint else {
            return .allow()
        }
        guard let address = IPAddress(endpoint.hostname) else {
            FilterEngine.logger.debug("Connection without an IP address: protocol \(flow.socketProtocol)")
            return .allow()
        }
        if endpoint.hostname == Identity.selfTestAddress {
            FilterEngine.shared.selfTestCaught()
            return .drop()
        }
        guard let country = FilterEngine.shared.country(of: address) else { return .allow() }

        FilterEngine.shared.record(BlockedEvent(
            kind: .connection, app: (flow.sourceProcessAuditToken ?? flow.sourceAppAuditToken).flatMap(appName),
            address: address.description, country: country, transport: UInt8(truncatingIfNeeded: flow.socketProtocol),
            port: UInt16(endpoint.port)))
        return .drop()
    }
}

/// "Safari" for a process inside Safari.app (helpers included), or the executable's name for command line tools.
private func appName(auditToken: Data) -> String? {
    guard auditToken.count == MemoryLayout<audit_token_t>.size else { return nil }
    var token = auditToken.withUnsafeBytes { $0.loadUnaligned(as: audit_token_t.self) }
    var path = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
    guard proc_pidpath_audittoken(&token, &path, UInt32(path.count)) > 0 else { return nil }
    let parts = String(cString: path).split(separator: "/")
    let app = parts.first { $0.hasSuffix(".app") }?.dropLast(4)
    return (app ?? parts.last).map(String.init)
}
