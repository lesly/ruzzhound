import RuzzhoundCore
import NetworkExtension
import os

/// Sees every new outgoing TCP and UDP connection before it leaves the app, and before a VPN encrypts it.
final class FilterDataProvider: NEFilterDataProvider {
    private let engine = FilterEngine.shared
    private let starts = OSAllocatedUnfairLock(initialState: ConnectionStarts())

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
        engine.setConnectionFilter(running: false)
        engine.saveNow()
        completionHandler()
    }

    override func handleNewFlow(_ flow: NEFilterFlow) -> NEFilterNewFlowVerdict {
        guard let flow = flow as? NEFilterSocketFlow else { return .allow() }
        guard let endpoint = flow.remoteEndpoint as? NWHostEndpoint else {
            // Some apps use UDP without saying where to. The address comes with the first data.
            return flow.socketProtocol == IPPROTO_UDP ? Self.lookAtStart : .allow()
        }
        if endpoint.hostname == Identity.selfTestAddress {
            engine.selfTestCaught()
            return .drop()
        }
        engine.connectionSeen()
        let name = siteName(of: flow, endpoint)
        if isBlocked(flow, endpoint, name: name) { return .drop() }
        return name == nil && engine.needsNames && mayGiveName(flow, endpoint) ? Self.lookAtStart : .allow()
    }

    /// The start of a connection that gave no site name, or no address. macOS holds it back until the answer.
    override func handleOutboundData(
        from flow: NEFilterFlow, readBytesStartOffset offset: Int, readBytes: Data
    ) -> NEFilterDataVerdict {
        guard let flow = flow as? NEFilterSocketFlow, let endpoint = flow.remoteEndpoint as? NWHostEndpoint else { return .allow() }
        if isBlocked(flow, endpoint, name: nil) { return .drop() }
        guard engine.needsNames, mayGiveName(flow, endpoint),
              let start = starts.withLock({ $0.add(readBytes, at: offset, of: flow.identifier) })
        else {
            starts.withLock { $0.forget(flow.identifier) }
            return .allow()
        }
        let reading = flow.socketProtocol == IPPROTO_UDP ? ServerName.inDatagrams(start) : ServerName.inStream(start)
        if reading == .incomplete, start.count < ServerName.maxBytes {
            return NEFilterDataVerdict(passBytes: 0, peekBytes: start.count + Self.firstLook)
        }
        starts.withLock { $0.forget(flow.identifier) }
        guard case .name(let name) = reading else { return .allow() }
        return isBlocked(flow, endpoint, name: name) ? .drop() : .allow()
    }

    override func handleOutboundDataComplete(for flow: NEFilterFlow) -> NEFilterDataVerdict {
        starts.withLock { $0.forget(flow.identifier) }
        return .allow()
    }

    // MARK: Deciding

    private static let firstLook = 4_096
    private static var lookAtStart: NEFilterNewFlowVerdict {
        .filterDataVerdict(withFilterInbound: false, peekInboundBytes: 0, filterOutbound: true, peekOutboundBytes: firstLook)
    }

    /// Web connections only. Other kinds have no name at the start, or wait for the other side to speak first.
    private func mayGiveName(_ flow: NEFilterSocketFlow, _ endpoint: NWHostEndpoint) -> Bool {
        flow.socketProtocol == IPPROTO_UDP ? endpoint.port == "443" : ["443", "80", "8443", "8080"].contains(endpoint.port)
    }

    private func isBlocked(_ flow: NEFilterSocketFlow, _ endpoint: NWHostEndpoint, name: String?) -> Bool {
        let address = IPAddress(endpoint.hostname)
        // The process that connects, and the app it does that for. They differ when macOS connects for an app.
        let tokens = [flow.sourceProcessAuditToken, flow.sourceAppAuditToken].compactMap { $0.flatMap(auditToken) }
        if engine.hasBlockedApps, address?.isLoopback != true,
           let (token, app) = tokens.lazy.compactMap({ token in sourceApp(token).map { (token, $0) } })
               .first(where: { self.engine.isBlocked(appAt: $0.1.path) }) {
            record(flow, endpoint, name: name, country: nil, isByName: nil, app: app, token: token)
            return true
        }
        // macOS also puts the site name on its own name lookups. Dropping those would make it think that the DNS server is
        // broken, and slow down everything else. The connection that follows is the one to stop.
        let isLookup = endpoint.port == "53"
        guard let found = engine.reason(toBlock: address, site: isLookup ? nil : name) else { return false }
        record(
            flow, endpoint, name: name, country: found.country, network: found.network, isByName: found.isByName,
            app: tokens.first.flatMap(sourceApp), token: tokens.first)
        return true
    }

    private func record(
        _ flow: NEFilterSocketFlow, _ endpoint: NWHostEndpoint, name: String?, country: Country?, network: String? = nil, isByName: Bool?,
        app: (name: String, path: String)?, token: audit_token_t?
    ) {
        engine.record(BlockedEvent(
            kind: .connection, app: app?.name, appPath: app?.path, host: name, address: endpoint.hostname,
            country: country, network: network, transport: UInt8(truncatingIfNeeded: flow.socketProtocol), port: UInt16(endpoint.port),
            isByName: isByName, user: token.map(audit_token_to_euid)))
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
private func sourceApp(_ token: audit_token_t) -> (name: String, path: String)? {
    var token = token
    var path = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
    guard proc_pidpath_audittoken(&token, &path, UInt32(path.count)) > 0 else { return nil }
    let parts = String(cString: path).split(separator: "/")
    if let index = parts.firstIndex(where: { $0.hasSuffix(".app") }) {
        return (String(parts[index].dropLast(4)), "/" + parts[...index].joined(separator: "/"))
    }
    return parts.last.map { (String($0), String(cString: path)) }
}
