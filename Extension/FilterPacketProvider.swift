import RuzzhoundCore
import NetworkExtension

/// Catches what the connection filter never sees: connections opened before protection started or before a country was
/// switched on, and protocols other than TCP and UDP. Looks at headers only.
final class FilterPacketProvider: NEFilterPacketProvider {
    override func startFilter(completionHandler: @escaping (Error?) -> Void) {
        packetHandler = { _, _, direction, bytes, length in
            guard direction == .outbound,
                  let packet = PacketHeader(ethernetFrame: UnsafeRawBufferPointer(start: bytes, count: length)),
                  let country = FilterEngine.shared.country(of: packet.destination)
            else { return .allow }
            FilterEngine.shared.record(BlockedEvent(
                kind: .packet, address: packet.destination.description, country: country, transport: packet.transport,
                port: packet.port, carriedData: packet.carriesData))
            return .drop
        }
        FilterEngine.shared.setPacketFilter(running: true)
        FilterEngine.logger.notice("Packet filter started")
        completionHandler(nil)
    }

    override func stopFilter(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
        FilterEngine.logger.notice("Packet filter stop, reason \(reason.rawValue, privacy: .public)")
        FilterEngine.shared.setPacketFilter(running: false)
        completionHandler()
    }
}
