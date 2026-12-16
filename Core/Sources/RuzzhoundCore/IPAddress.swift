import Darwin

/// Integer form of an IP address that a CIDR table can sort and mask.
public protocol AddressBits: Comparable, Hashable, Sendable, CustomStringConvertible {
    static var bitWidth: Int { get }
    init?(_ text: String)
    func masked(to prefix: Int) -> Self
}

public struct IPv4: AddressBits {
    public static let bitWidth = 32
    public let value: UInt32

    public init(value: UInt32) { self.value = value }

    public init?(_ text: String) {
        var address = in_addr()
        guard inet_pton(AF_INET, text, &address) == 1 else { return nil }
        value = UInt32(bigEndian: address.s_addr)
        // inet_pton lets leading zeros through ("01.2.3.4"), which other tools read as octal.
        if description != text { return nil }
    }

    public func masked(to prefix: Int) -> IPv4 {
        IPv4(value: prefix == 0 ? 0 : value & (UInt32.max << (32 - UInt32(prefix))))
    }

    public static func < (a: IPv4, b: IPv4) -> Bool { a.value < b.value }

    public var description: String {
        "\(value >> 24).\(value >> 16 & 255).\(value >> 8 & 255).\(value & 255)"
    }
}

public struct IPv6: AddressBits {
    public static let bitWidth = 128
    public let high: UInt64
    public let low: UInt64

    public init(high: UInt64, low: UInt64) {
        self.high = high
        self.low = low
    }

    public init?(_ text: String) {
        var address = in6_addr()
        guard inet_pton(AF_INET6, text, &address) == 1 else { return nil }
        self = withUnsafeBytes(of: &address) { IPv6(bytes: $0) }
    }

    /// `bytes` must hold at least 16 bytes in network order.
    init(bytes: UnsafeRawBufferPointer) {
        high = UInt64(bigEndian: bytes.loadUnaligned(fromByteOffset: 0, as: UInt64.self))
        low = UInt64(bigEndian: bytes.loadUnaligned(fromByteOffset: 8, as: UInt64.self))
    }

    public func masked(to prefix: Int) -> IPv6 {
        if prefix == 0 { return IPv6(high: 0, low: 0) }
        if prefix <= 64 { return IPv6(high: high & (UInt64.max << (64 - UInt64(prefix))), low: 0) }
        return IPv6(high: high, low: low & (UInt64.max << (128 - UInt64(prefix))))
    }

    public static func < (a: IPv6, b: IPv6) -> Bool { a.high != b.high ? a.high < b.high : a.low < b.low }

    /// The IPv4 destination inside ::ffff:0:0/96 (IPv4-mapped) or 64:ff9b::/96 (NAT64), where the traffic really ends up.
    public var embeddedIPv4: IPv4? {
        let isMapped = high == 0 && low >> 32 == 0xffff
        let isNAT64 = high == 0x0064_ff9b_0000_0000 && low >> 32 == 0
        return isMapped || isNAT64 ? IPv4(value: UInt32(truncatingIfNeeded: low)) : nil
    }

    public var description: String {
        var address = in6_addr()
        withUnsafeMutableBytes(of: &address) {
            $0.storeBytes(of: high.bigEndian, toByteOffset: 0, as: UInt64.self)
            $0.storeBytes(of: low.bigEndian, toByteOffset: 8, as: UInt64.self)
        }
        var buffer = [CChar](repeating: 0, count: Int(INET6_ADDRSTRLEN))
        inet_ntop(AF_INET6, &address, &buffer, socklen_t(buffer.count))
        return String(cString: buffer)
    }
}

public enum IPAddress: Hashable, Sendable, CustomStringConvertible {
    case v4(IPv4)
    case v6(IPv6)

    /// Parses an address, dropping an IPv6 zone such as "%en0". IPv4 carried inside IPv6 becomes `.v4`.
    public init?(_ text: String) {
        if let v4 = IPv4(text) {
            self = .v4(v4)
        } else if let v6 = IPv6(String(text.prefix { $0 != "%" })) {
            self = IPAddress(v6)
        } else {
            return nil
        }
    }

    init(_ v6: IPv6) { self = v6.embeddedIPv4.map(IPAddress.v4) ?? .v6(v6) }

    /// This Mac itself.
    public var isLoopback: Bool {
        switch self {
        case .v4(let address): address.value >> 24 == 127
        case .v6(let address): address.high == 0 && address.low == 1
        }
    }

    public var description: String {
        switch self {
        case .v4(let address): address.description
        case .v6(let address): address.description
        }
    }
}
