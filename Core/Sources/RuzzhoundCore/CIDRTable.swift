public struct CIDR<Address: AddressBits>: Hashable, Sendable, CustomStringConvertible {
    public let base: Address
    public let prefix: UInt8

    /// Strict "address/prefix": both parts present, prefix in range and no host bits set.
    public init?(_ text: some StringProtocol) {
        let parts = text.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 2,
              let base = Address(String(parts[0])),
              (1...3).contains(parts[1].utf8.count),
              parts[1].utf8.allSatisfy({ (48...57).contains($0) }),
              let prefix = Int(parts[1]), prefix <= Address.bitWidth,
              base.masked(to: prefix) == base
        else { return nil }
        self.base = base
        self.prefix = UInt8(prefix)
    }

    public func contains(_ address: Address) -> Bool { address.masked(to: Int(prefix)) == base }
    public func overlaps(_ other: CIDR) -> Bool { contains(other.base) || other.contains(base) }
    public var description: String { "\(base)/\(prefix)" }
}

/// Sorted, non-overlapping CIDR blocks with binary search lookup.
public struct CIDRTable<Address: AddressBits>: Equatable, Sendable {
    public let blocks: [CIDR<Address>]

    /// Two CIDR blocks are either separate or nested, so dropping the nested ones removes every overlap.
    public init(_ unsorted: [CIDR<Address>] = []) {
        let sorted = unsorted.sorted { $0.base != $1.base ? $0.base < $1.base : $0.prefix < $1.prefix }
        var kept: [CIDR<Address>] = []
        kept.reserveCapacity(sorted.count)
        for block in sorted where kept.last?.contains(block.base) != true { kept.append(block) }
        blocks = kept
    }

    public func contains(_ address: Address) -> Bool {
        var low = 0
        var high = blocks.count
        while low < high {
            let middle = (low + high) / 2
            if blocks[middle].base <= address { low = middle + 1 } else { high = middle }
        }
        return low > 0 && blocks[low - 1].contains(address)
    }

    /// Share of the whole address space covered, from 0 to 1.
    public var coverage: Double {
        blocks.reduce(0) { $0 + 1 / Double(sign: .plus, exponent: Int($1.prefix), significand: 1) }
    }
}
