/// Destination, protocol, port and size of one IP packet. Reads headers only, never the content.
public struct PacketHeader: Equatable, Sendable {
    public var destination: IPAddress
    public var transport: UInt8
    public var port: UInt16?
    /// The packet carries content, judged by the lengths in its headers.
    public var carriesData = false

    init(destination: IPAddress, transport: UInt8, port: UInt16?, carriesData: Bool = false) {
        self.destination = destination
        self.transport = transport
        self.port = port
        self.carriesData = carriesData
    }

    /// `frame` starts at the link layer. Returns nil for anything without a complete IP header (ARP, truncated frames).
    public init?(ethernetFrame frame: UnsafeRawBufferPointer) {
        var offset = 12
        guard var type = frame.uint16(at: offset) else { return nil }
        while type == 0x8100 || type == 0x88a8 {  // VLAN tags
            offset += 4
            guard let next = frame.uint16(at: offset) else { return nil }
            type = next
        }
        guard type == 0x0800 || type == 0x86dd, frame.count > offset + 2 else { return nil }
        self.init(ipPacket: UnsafeRawBufferPointer(rebasing: frame[(offset + 2)...]))
    }

    public init?(ipPacket packet: UnsafeRawBufferPointer) {
        guard let first = packet.first else { return nil }
        switch first >> 4 {
        case 4: self.init(ipv4: packet)
        case 6: self.init(ipv6: packet)
        default: return nil
        }
    }

    private init?(ipv4 packet: UnsafeRawBufferPointer) {
        let headerLength = Int(packet[0] & 0x0f) * 4
        guard headerLength >= 20, packet.count >= headerLength else { return nil }
        destination = .v4(IPv4(value: UInt32(bigEndian: packet.loadUnaligned(fromByteOffset: 16, as: UInt32.self))))
        transport = packet[9]
        // Only the first fragment carries ports.
        let isFirstFragment = (UInt16(packet[6]) << 8 | UInt16(packet[7])) & 0x1fff == 0
        port = isFirstFragment ? packet.port(of: transport, at: headerLength) : nil
        let end = Int(UInt16(packet[2]) << 8 | UInt16(packet[3]))
        // A later fragment has no TCP or UDP header: everything after its IP header is content, and stays unread.
        carriesData = isFirstFragment ? packet.hasContent(of: transport, at: headerLength, end: end) : end > headerLength
    }

    private init?(ipv6 packet: UnsafeRawBufferPointer) {
        guard packet.count >= 40 else { return nil }
        destination = IPAddress(IPv6(bytes: UnsafeRawBufferPointer(rebasing: packet[24..<40])))
        var next = packet[6]
        var offset = 40
        // Hop-by-hop, routing and destination options come before the transport header.
        while [0, 43, 60].contains(next), packet.count >= offset + 2 {
            next = packet[offset]
            offset += (Int(packet[offset + 1]) + 1) * 8
        }
        transport = next
        port = packet.port(of: next, at: offset)
        carriesData = packet.hasContent(
            of: next, at: offset, end: 40 + Int(UInt16(packet[4]) << 8 | UInt16(packet[5])))
    }
}

private extension UnsafeRawBufferPointer {
    func uint16(at offset: Int) -> UInt16? {
        count >= offset + 2 ? UInt16(self[offset]) << 8 | UInt16(self[offset + 1]) : nil
    }

    func port(of transport: UInt8, at offset: Int) -> UInt16? {
        transport == 6 || transport == 17 ? uint16(at: offset + 2) : nil
    }

    /// Compares where the TCP or UDP header ends with where the packet ends. `end` comes from the IP header.
    func hasContent(of transport: UInt8, at offset: Int, end: Int) -> Bool {
        switch transport {
        case 6 where count > offset + 12: end > offset + Int(self[offset + 12] >> 4) * 4
        case 17: end > offset + 8
        default: false
        }
    }
}
