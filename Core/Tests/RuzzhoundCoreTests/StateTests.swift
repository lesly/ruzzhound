import Foundation
import Testing
@testable import RuzzhoundCore

@Suite struct PacketTests {
    private func parse(_ bytes: [UInt8]) -> PacketHeader? { bytes.withUnsafeBytes { PacketHeader(ethernetFrame: $0) } }
    private let macs = [UInt8](repeating: 0, count: 12)
    private let tcp4: [UInt8] = [0x45, 0, 0, 40, 0, 0, 0x40, 0, 64, 6, 0, 0, 192, 168, 1, 2, 77, 88, 8, 8, 0xc0, 0, 1, 0xbb]

    @Test func readsIPv4() {
        let header = parse(macs + [8, 0] + tcp4)
        #expect(header == PacketHeader(destination: IPAddress("77.88.8.8")!, transport: 6, port: 443))
        #expect(parse(macs + [0x81, 0, 0, 5, 8, 0] + tcp4) == header)
    }

    @Test func readsIPv6WithExtensionHeader() {
        var packet: [UInt8] = [0x60, 0, 0, 0, 0, 12, 0, 64] + [UInt8](repeating: 0, count: 16)
        packet += [0x2a, 2, 6, 0xb8] + [UInt8](repeating: 0, count: 11) + [1]
        packet += [17, 0, 0, 0, 0, 0, 0, 0] + [0xc0, 0, 0, 53]
        #expect(parse(macs + [0x86, 0xdd] + packet) == PacketHeader(destination: IPAddress("2a02:6b8::1")!, transport: 17, port: 53))
    }

    @Test func tellsContentFromEmptyPackets() {
        func tcp(total: UInt8, flags: UInt8 = 0x10) -> Bool? {
            var packet = tcp4 + [UInt8](repeating: 0, count: 8) + [0x50, flags] + [UInt8](repeating: 0, count: 60)
            packet[3] = total
            return parse(macs + [8, 0] + packet)?.carriesData
        }
        #expect(tcp(total: 40) == false)  // 20 bytes IP + 20 bytes TCP
        #expect(tcp(total: 41) == true)
        var udp = tcp4
        udp[9] = 17
        udp[3] = 28
        #expect(parse(macs + [8, 0] + udp)?.carriesData == false)
        udp[3] = 60
        #expect(parse(macs + [8, 0] + udp)?.carriesData == true)
        var ping = tcp4
        ping[9] = 1
        #expect(parse(macs + [8, 0] + ping)?.carriesData == false)
    }

    @Test func ignoresPortsInLaterFragments() {
        var packet = tcp4
        packet[7] = 8
        #expect(parse(macs + [8, 0] + packet)?.port == nil)
    }

    @Test func neverReadsContentOfLaterFragments() {
        let start = tcp4 + [UInt8](repeating: 0, count: 8)
        for content in [UInt8(0), 0x50, 0xf0] {
            var packet = start + [content] + [UInt8](repeating: 0, count: 7)
            packet[7] = 8
            #expect(parse(macs + [8, 0] + packet)?.carriesData == true, "\(content)")
        }
    }

    @Test func survivesTruncatedFrames() {
        let frame = macs + [8, 0] + tcp4
        for size in 0..<34 { #expect(parse(Array(frame.prefix(size))) == nil, "\(size)") }
        #expect(parse(macs + [8, 6] + tcp4) == nil)
        #expect(parse(macs + [8, 0, 0x41] + tcp4.dropFirst()) == nil)
    }

    @Test func survivesRandomBytes() {
        for _ in 0..<20_000 {
            let bytes = (0..<Int.random(in: 0...90)).map { _ in UInt8.random(in: 0...255) }
            _ = parse(bytes)
            _ = bytes.withUnsafeBytes { PacketHeader(ipPacket: $0) }
        }
    }
}

@Suite struct LogTests {
    private let start = Date(timeIntervalSince1970: 1_790_000_000)
    private func event(_ address: String = "77.88.8.8", kind: BlockedEvent.Kind = .connection, after seconds: TimeInterval = 0) -> BlockedEvent {
        BlockedEvent(kind: kind, date: start + seconds, app: "Safari", address: address, country: .russia, transport: 6, port: 443)
    }

    @Test func mergesRepeatsAndCountsKindsApart() {
        var log = BlockLog()
        log.record(event())
        log.record(event(after: 10))
        log.record(event(kind: .packet, after: 20))
        log.record(event(after: 100))
        #expect(log.events.map(\.count) == [2, 1, 1])
        #expect(log.today(now: start + 100) == (3, 1))
        #expect(Set(log.events.map(\.id)).count == 3)
    }

    @Test func describesInPlainWords() {
        var web = event()
        #expect(web.purpose == "Web, encrypted" && web.outcome == "Nothing was sent" && web.destination == "77.88.8.8")
        web.host = "example.ru"
        web.port = 80
        #expect(web.purpose == "Web, not encrypted" && web.destination == "example.ru")
        var log = BlockLog()
        log.record(event(kind: .packet))
        #expect(log.events[0].outcome == "Cut off")
        var full = event(kind: .packet, after: 5)
        full.carriedData = true
        log.record(full)
        #expect(log.events.count == 1 && log.events[0].outcome == "Cut off while sending data")
    }

    @Test func findsTheAppBehindPackets() {
        func row(_ id: Int, _ app: String?, after: TimeInterval = 0, address: String = "77.88.8.8", port: UInt16 = 443) -> BlockedEvent {
            BlockedEvent(
                id: id, kind: app == nil ? .packet : .connection, date: start + after, app: app, address: address,
                country: .russia, transport: 6, port: port)
        }
        // The packet can come first or last.
        #expect([row(1, nil), row(2, "Mail", after: 0.1)].likelySources()[1]?.app == "Mail")
        #expect([row(1, "Mail"), row(2, nil, after: 30)].likelySources()[2]?.app == "Mail")
        #expect([row(1, "Mail"), row(2, "Mail", after: 9), row(3, nil, after: 10)].likelySources()[3]?.id == 2)
        // Another time, address or port, or two apps at once: nobody knows.
        #expect([row(1, "Mail"), row(2, nil, after: 60)].likelySources().isEmpty)
        #expect([row(1, "Mail"), row(2, nil, address: "77.88.8.1")].likelySources().isEmpty)
        #expect([row(1, "Mail"), row(2, nil, port: 80)].likelySources().isEmpty)
        #expect([row(1, "Mail"), row(2, "Safari"), row(3, nil)].likelySources().isEmpty)
    }

    @Test func marksCommandLineTools() {
        func label(_ path: String?) -> String? {
            BlockedEvent(kind: .connection, app: "curl", appPath: path, address: "77.88.8.8", country: .russia, transport: 6).appLabel
        }
        #expect(label("/usr/bin/curl") == "curl (command line tool)")
        #expect(label("/Applications/curl.app") == "curl")
        #expect(label(nil) == "curl")
        let ping = BlockedEvent(kind: .connection, address: "77.88.8.8", country: .russia, transport: 1, port: 0)
        #expect(ping.port == nil && ping.appLabel == nil)
    }

    /// A log saved by an older version has no site name and no size.
    @Test func readsOlderLogs() throws {
        let old = #"{"id":1,"kind":"packet","date":0,"address":"77.88.8.8","country":"RU","transport":6,"port":443,"count":2}"#
        #expect(try JSONDecoder().decode(BlockedEvent.self, from: Data(old.utf8)).outcome == "Cut off")
        #expect(try JSONDecoder().decode(BlockedEvent.self, from: Data(old.utf8)).protocolLabel == "TCP 443")
        let ping = old.replacingOccurrences(of: #""transport":6,"port":443"#, with: #""transport":1,"port":0"#)
        #expect(try JSONDecoder().decode(BlockedEvent.self, from: Data(ping.utf8)).protocolLabel == "ICMP")
    }

    @Test func totalsRestartEachDay() {
        var log = BlockLog()
        log.record(event())
        #expect(log.today(now: start + 86_400) == (0, 0))
        log.record(event(after: 86_400))
        #expect(log.today(now: start + 86_400) == (1, 0))
    }

    @Test func keepsWithinLimits() {
        var log = BlockLog()
        for i in 0..<1_200 { log.record(event("77.88.\(i / 256).\(i % 256)")) }
        #expect(log.events.count == BlockLog.maxEvents)
        #expect(log.events.last?.address == "77.88.4.175")
        log.record(event(after: BlockLog.maxAge + 1))
        #expect(log.events.count == 1)
        log.clear(for: 501)
        #expect(log.events.isEmpty && log.today(now: start + BlockLog.maxAge + 1) == (0, 0))
    }

    @Test func forgetsOldRowsWithoutNewOnes() {
        var log = BlockLog()
        log.record(event())
        let keeps = log.trim(now: start + BlockLog.maxAge)
        let removes = log.trim(now: start + BlockLog.maxAge + 1)
        #expect(!keeps && removes && log.events.isEmpty)
    }

    @Test func keepsAccountsApart() {
        var log = BlockLog()
        for user in [501, 502, 0, nil] as [UInt32?] {
            var row = event(kind: user == nil ? .packet : .connection)
            row.user = user
            log.record(row)
        }
        #expect(log.events.count == 4)
        #expect(log.events(for: 501).map(\.user) == [501, 0, nil])
        log.clear(for: 501)
        #expect(log.events.map(\.user) == [502])
    }
}

@Suite struct PolicyTests {
    @Test func survivesSaveAndLoad() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ruzzhound-policy-\(UUID()).json")
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(Policy().countries == [.russia, .belarus])
        #expect(try JSONDecoder().decode(Policy.self, from: Data(#"{"countries":["RU"]}"#.utf8)) == Policy(countries: [.russia]))
        let policy = Policy(countries: [.iran, .northKorea], usesSiteNames: false, unblocked: ["example.ru"])
        try policy.write(to: url)
        #expect(try Policy(contentsOf: url) == policy)
        try Data("{".utf8).write(to: url)
        #expect(throws: (any Error).self) { try Policy(contentsOf: url) }
    }
}

@Suite struct UnblockTests {
    @Test func includesNamesUnderTheSite() {
        let policy = Policy(unblocked: ["Example.RU."])
        for name in ["example.ru", "EXAMPLE.ru.", "api.example.ru", "a.b.example.ru"] { #expect(policy.isUnblocked(name), "\(name)") }
        for name in ["ru", "other.ru", "notexample.ru", "example.ru.com", "77.88.8.8"] { #expect(!policy.isUnblocked(name), "\(name)") }
        #expect(!Policy(unblocked: ["api.example.ru"]).isUnblocked("example.ru")); #expect(Policy(unblocked: ["example.ru"]).unblockedEntry(for: "private.api.example.ru") == "example.ru")
    }

    @Test func blocksAgainFromBelow() {
        var policy = Policy(unblocked: ["example.ru", "other.ru"])
        policy.setUnblocked("api.example.ru", false)
        #expect(!policy.isUnblocked("api.example.ru") && !policy.isUnblocked("example.ru"))
        #expect(policy.unblocked == ["other.ru"])
    }

    @Test func eachSiteGetsItsOwnRow() {
        var log = BlockLog()
        for host in ["a.example.ru", "b.example.ru", "a.example.ru"] {
            log.record(BlockedEvent(kind: .connection, app: "Browser", host: host, address: "77.88.8.8", country: .russia, transport: 6, port: 443))
        }
        #expect(log.events.map(\.host) == ["a.example.ru", "b.example.ru"] && log.events[0].count == 2)
    }

    @Test func blocksARowAgainByNameAndAddress() {
        let row = BlockedEvent(kind: .connection, host: "a.example.ru", address: "77.88.8.8", country: .russia, transport: 6)
        var policy = Policy(unblocked: ["77.88.8.8"])
        #expect(policy.isUnblocked(row))
        policy.setUnblocked(row, true)
        policy.setUnblocked(row, false)
        #expect(policy.unblocked.isEmpty && !policy.isUnblocked(row))
        policy.setUnblocked(row, true)
        #expect(policy.unblocked == ["a.example.ru"])
    }

    @Test func worksForAddresses() {
        var policy = Policy()
        policy.setUnblocked("77.88.8.8", true)
        policy.setUnblocked("2A02:6B8:0::FEED:0FF", true)
        #expect(policy.isUnblocked("77.88.8.8") && policy.isUnblocked("2a02:6b8::feed:ff"))
        #expect(!policy.isUnblocked("77.88.8.1") && !policy.isUnblocked("8.8"))
        policy.setUnblocked("77.88.8.8", false)
        #expect(!policy.isUnblocked("77.88.8.8"))
    }
}

@Suite struct ProtectionTests {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)
    private func state(_ change: (inout FilterStatus?) -> Void = { _ in }, approval: Bool = false, installed: Bool = true, enabled: Bool = true, starting: Bool = false) -> Protection {
        var status: FilterStatus? = FilterStatus(version: "1", connectionFilterRunning: true, packetFilterRunning: true, selfTestPassed: now - 60, policy: Policy(), databaseUpdated: now)
        change(&status)
        return Protection(isInstalled: installed, needsApproval: approval, isEnabled: enabled, isStarting: starting, status: status, now: now)
    }
    private func isProblem(_ state: Protection) -> Bool { if case .problem = state { true } else { false } }

    @Test func activeOnlyWhenEverythingIsConfirmed() {
        #expect(state() == .active)
        #expect(state(enabled: false) == .paused)
        #expect(state(approval: true) == .permissionRequired)
        #expect(state(installed: false) == .permissionRequired)
        #expect(state({ $0 = nil }, starting: true) == .starting)
        #expect(isProblem(state({ $0 = nil })))
        #expect(isProblem(state({ $0?.connectionFilterRunning = false })))
        #expect(isProblem(state({ $0?.packetFilterRunning = false })))
        #expect(state({ $0?.packetFilterRunning = false }, starting: true) == .starting)
        #expect(isProblem(state({ $0?.selfTestPassed = nil })))
        #expect(isProblem(state({ $0?.selfTestPassed = now - 16 * 60 })))
        #expect(isProblem(state({ $0?.selfTestPassed = nil; $0?.connectionSeen = now - 16 * 60 })))
        #expect(state({ $0?.selfTestPassed = nil; $0?.connectionSeen = now - 5 }) == .active)
        #expect(isProblem(state({ $0?.policy.countries = [] })))
        #expect(isProblem(state({ $0?.databaseUpdated = nil })))
        #expect(state({ $0?.databaseUpdated = now - 15 * 86_400 }) == .problem(Protection.oldLists))
        #expect(state({ $0?.policy = Policy(countries: []) }) == .problem("No country is selected, so nothing is blocked."))
        #expect(state({ $0?.policy = Policy(countries: [], blocksPropaganda: true) })
            == .problem("No country is selected. Only propaganda sites are stopped."))
        #expect(state({ $0?.policy = Policy(countries: [], blocksPropaganda: true, blockedApps: [BlockedApp(key: "a", name: "A")]) })
            == .problem("No country is selected. Only propaganda sites and the apps that you blocked are stopped."))
    }
}
