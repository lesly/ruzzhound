/// Strict reader for IPdeny zone files. One bad line rejects the whole file.
public enum ZoneFile {
    public enum Problem: Error, Equatable, CustomStringConvertible {
        case empty
        case malformed(line: Int)
        case dangerous(String)
        case coversTooMuch
        case shrankTooMuch

        public var description: String {
            switch self {
            case .empty: "the list is empty"
            case .malformed(let line): "line \(line) is not a valid IP range"
            case .dangerous(let range): "\(range) must never be blocked"
            case .coversTooMuch: "the list covers far too many addresses"
            case .shrankTooMuch: "the list lost more than half of its addresses"
            }
        }
    }

    public static func parseIPv4(_ text: String) throws -> CIDRTable<IPv4> {
        // Russia covers about 1% of IPv4. 4% leaves room to grow without letting a broken file block the internet.
        try parse(text, shortestPrefix: 8, protected: protectedIPv4, maxCoverage: 0.04)
    }

    public static func parseIPv6(_ text: String) throws -> CIDRTable<IPv6> {
        let table = try parse(text, shortestPrefix: 16, protected: protectedIPv6, maxCoverage: 0.001)
        // Only 2000::/3 is public unicast space. Anything else is local, multicast or reserved.
        if let outside = table.blocks.first(where: { $0.base.high >> 61 != 1 }) {
            throw Problem.dangerous(outside.description)
        }
        return table
    }

    /// Refuses a new list that covers less than half of what the last good one did.
    public static func checkShrink<A>(from old: CIDRTable<A>, to new: CIDRTable<A>) throws {
        if new.coverage < old.coverage / 2 { throw Problem.shrankTooMuch }
    }

    private static func parse<A>(
        _ text: String, shortestPrefix: UInt8, protected: [CIDR<A>], maxCoverage: Double
    ) throws -> CIDRTable<A> {
        var blocks: [CIDR<A>] = []
        // "\r\n" is one Character in Swift, so split on isNewline rather than on "\n".
        for (index, line) in text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).enumerated() {
            if line.isEmpty { continue }
            guard let block = CIDR<A>(line) else { throw Problem.malformed(line: index + 1) }
            if block.prefix < shortestPrefix || protected.contains(where: block.overlaps) {
                throw Problem.dangerous(block.description)
            }
            blocks.append(block)
        }
        if blocks.isEmpty { throw Problem.empty }
        let table = CIDRTable(blocks)
        if table.coverage > maxCoverage { throw Problem.coversTooMuch }
        return table
    }

    /// Local, reserved and multicast space, plus a few public resolvers and Apple's network as a sanity check.
    private static let protectedIPv4: [CIDR<IPv4>] = [
        "0.0.0.0/8", "10.0.0.0/8", "100.64.0.0/10", "127.0.0.0/8", "169.254.0.0/16", "172.16.0.0/12",
        "192.0.0.0/24", "192.0.2.0/24", "192.168.0.0/16", "198.18.0.0/15", "198.51.100.0/24", "203.0.113.0/24",
        "224.0.0.0/3", "1.1.1.0/24", "8.8.8.0/24", "9.9.9.0/24", "17.0.0.0/8",
    ].map { CIDR($0)! }

    private static let protectedIPv6: [CIDR<IPv6>] = [
        "2001::/32", "2001:db8::/32", "2002::/16", "2606:4700:4700::/48", "2001:4860:4860::/48",
    ].map { CIDR($0)! }
}
