import Testing
@testable import RuzzhoundCore

@Suite struct AddressTests {
    @Test(arguments: ["1.2.3", "01.2.3.4", "1.2.3.256", "0x1.2.3.4", "", " 1.2.3.4", "1.2.3.4.5"])
    func rejectsBadIPv4(_ text: String) { #expect(IPAddress(text) == nil) }

    @Test func parsesAndPrints() {
        #expect(IPAddress("77.88.8.8")?.description == "77.88.8.8")
        #expect(IPAddress("2a02:06b8:0::feed:0ff")?.description == "2a02:6b8::feed:ff")
        #expect(IPAddress("fe80::1%en0")?.description == "fe80::1")
    }

    @Test func unwrapsIPv4InsideIPv6() {
        #expect(IPAddress("::ffff:77.88.8.8") == .v4(IPv4("77.88.8.8")!))
        #expect(IPAddress("64:ff9b::4d58:808") == .v4(IPv4("77.88.8.8")!))
        #expect(IPAddress("::fffe:77.88.8.8") != .v4(IPv4("77.88.8.8")!))
        #expect(IPAddress("2001:db8::ffff:1.2.3.4") != .v4(IPv4("1.2.3.4")!))
    }

    @Test(arguments: ["1.2.3.0", "1.2.3.0/", "1.2.3.0/33", "1.2.3.0/-1", "1.2.3.0/+24", "1.2.3.1/24", "1.2.3.0/24/1", "1.2.3.0/24 ", "a/24"])
    func rejectsBadIPv4Range(_ text: String) { #expect(CIDR<IPv4>(text) == nil) }

    @Test(arguments: ["2a02::/129", "2a02::1/32", "2a02:/32", "1.2.3.0/24", "2a02::"])
    func rejectsBadIPv6Range(_ text: String) { #expect(CIDR<IPv6>(text) == nil) }
}

@Suite struct TableTests {
    private func v4(_ ranges: String...) -> CIDRTable<IPv4> { CIDRTable(ranges.map { CIDR($0)! }) }
    private func v6(_ ranges: String...) -> CIDRTable<IPv6> { CIDRTable(ranges.map { CIDR($0)! }) }

    @Test func ipv4Boundaries() {
        let table = v4("5.8.0.0/22", "2.56.24.0/22", "255.255.255.255/32", "0.0.0.0/32")
        for inside in ["2.56.24.0", "2.56.27.255", "5.8.0.0", "5.8.3.255", "255.255.255.255", "0.0.0.0"] {
            #expect(table.contains(IPv4(inside)!), "\(inside)")
        }
        for outside in ["2.56.23.255", "2.56.28.0", "5.7.255.255", "5.8.4.0", "255.255.255.254", "0.0.0.1"] {
            #expect(!table.contains(IPv4(outside)!), "\(outside)")
        }
    }

    @Test func ipv6Boundaries() {
        let table = v6("2a02:6b8::/32", "2001:678:14::/46", "2a00:1:2:3:8000::/65")
        for inside in ["2a02:6b8::", "2a02:6b8:ffff:ffff:ffff:ffff:ffff:ffff", "2001:678:17:ffff::1", "2a00:1:2:3:8000::", "2a00:1:2:3:ffff::"] {
            #expect(table.contains(IPv6(inside)!), "\(inside)")
        }
        for outside in ["2a02:6b7:ffff:ffff:ffff:ffff:ffff:ffff", "2a02:6b9::", "2001:678:18::", "2001:678:13:ffff::", "2a00:1:2:3:7fff::"] {
            #expect(!table.contains(IPv6(outside)!), "\(outside)")
        }
    }

    @Test func dropsNestedAndDuplicateRanges() {
        let table = v4("10.1.0.0/16", "10.1.2.0/24", "10.1.0.0/16", "10.1.255.0/24", "10.2.0.0/16")
        #expect(table.blocks.map(\.description) == ["10.1.0.0/16", "10.2.0.0/16"])
        #expect(table.contains(IPv4("10.1.200.1")!))
        #expect(table.contains(IPv4("10.1.255.255")!))
    }

    @Test func emptyTableMatchesNothing() {
        #expect(!v4().contains(IPv4("0.0.0.0")!))
        #expect(!v6().contains(IPv6("::")!))
    }

    /// Compares the binary search with a plain scan over the real Russian list.
    @Test func agreesWithPlainScan() throws {
        let table = try BuiltInLists.load().ranges[.russia]!.v4
        var random = SystemRandomNumberGenerator()
        for _ in 0..<2_000 {
            let address = IPv4(value: random.next())
            #expect(table.contains(address) == table.blocks.contains { $0.contains(address) })
        }
    }
}
