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
        if endpoint.hostname == Identity.selfTestAddress {
            FilterEngine.shared.selfTestCaught()
            return .drop()
        }
        FilterEngine.shared.connectionSeen()
        let name = siteName(of: flow, endpoint)
        // macOS also puts the site name on its own name lookups. Dropping those would make it think that the DNS server is
        // broken, and slow down everything else. The connection that follows is the one to stop.
        let isLookup = endpoint.port == "53"
        guard let found = FilterEngine.shared.country(of: IPAddress(endpoint.hostname), site: isLookup ? nil : name) else {
            return .allow()
        }

        let token = (flow.sourceProcessAuditToken ?? flow.sourceAppAuditToken).flatMap(auditToken)
        let app = token.flatMap(blockedApp)
        FilterEngine.shared.record(BlockedEvent(
            kind: .connection, app: app?.name, appPath: app?.path, host: name, address: endpoint.hostname,
            country: found.country, transport: UInt8(truncatingIfNeeded: flow.socketProtocol), port: UInt16(endpoint.port),
            isByName: found.isByName, user: token.map(audit_token_to_euid)))
        return .drop()
    }
}

/// The name the app asked for. macOS knows it when the app uses Apple's networking, and leaves it out otherwise.
private func siteName(of flow: NEFilterSocketFlow, _ endpoint: NWHostEndpoint) -> String? {
    [flow.remoteHostname, endpoint.hostname].compactMap { $0 }.first { !$0.isEmpty && IPAddress($0) == nil }
        .map { String($0.prefix(253)) }
}

private func auditToken(_ data: Data) -> audit_token_t? {
    guard data.count == MemoryLayout<audit_token_t>.size else { return nil }
    return data.withUnsafeBytes { $0.loadUnaligned(as: audit_token_t.self) }
}

/// Safari.app for a process inside it (helpers included), or the executable itself for command line tools.
private func blockedApp(_ token: audit_token_t) -> (name: String, path: String)? {
    var token = token
    var path = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
    guard proc_pidpath_audittoken(&token, &path, UInt32(path.count)) > 0 else { return nil }
    let parts = String(cString: path).split(separator: "/")
    if let index = parts.firstIndex(where: { $0.hasSuffix(".app") }) {
        return (String(parts[index].dropLast(4)), "/" + parts[...index].joined(separator: "/"))
    }
    return parts.last.map { (String($0), String(cString: path)) }
}
