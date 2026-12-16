import Foundation
import Testing
@testable import RuzzhoundCore

@Suite struct ServerNameTests {
    private func number(_ value: Int, _ size: Int) -> [UInt8] { (0..<size).reversed().map { UInt8(value >> ($0 * 8) & 0xff) } }

    /// A hello as in RFC 8446. `padding` makes it as long as those of today's browsers.
    private func hello(_ name: String?, padding: Int = 0) -> [UInt8] {
        var extensions = number(21, 2) + number(padding, 2) + [UInt8](repeating: 0, count: padding)
        if let name {
            let host = [0] + number(name.utf8.count, 2) + Array(name.utf8)
            extensions += number(0, 2) + number(host.count + 2, 2) + number(host.count, 2) + host
        }
        let body = [3, 3] + [UInt8](repeating: 7, count: 32) + [0] + number(2, 2) + [0x13, 0x01] + [1, 0]
            + number(extensions.count, 2) + extensions
        return [1] + number(body.count, 3) + body
    }

    private func records(_ hello: [UInt8], size: Int = 16_000) -> Data {
        Data(stride(from: 0, to: hello.count, by: size).flatMap { start -> [UInt8] in
            let part = hello[start..<min(start + size, hello.count)]
            return [0x16, 3, 1] + number(part.count, 2) + part
        })
    }

    @Test func readsTheNameInAHello() {
        #expect(ServerName.inStream(records(hello("MC.Yandex.com"))) == .name("mc.yandex.com"))
        #expect(ServerName.inStream(records(hello("example.com", padding: 5_000))) == .name("example.com"))
        #expect(ServerName.inStream(records(hello("example.com", padding: 300), size: 50)) == .name("example.com"))
        #expect(ServerName.inStream(records(hello(nil))) == .none)
        #expect(ServerName.inStream(records(hello("192.0.2.1"))) == .none)
        #expect(ServerName.inStream(records(hello("bad name<>"))) == .none)
    }

    /// Whatever part arrives first, the answer is never wrong, only later.
    @Test func waitsForTheRest() {
        for data in [records(hello("example.com", padding: 200)), records(hello("example.com", padding: 200), size: 60)] {
            for length in 0..<data.count {
                let reading = ServerName.inStream(data.prefix(length))
                #expect(reading == .incomplete || reading == .name("example.com"), "\(length)")
            }
        }
    }

    /// macOS hands over the start in pieces, and says where each belongs.
    @Test func putsPiecesTogether() throws {
        let request = Data("GET / HTTP/1.1\r\nHost: mc.yandex.com\r\n\r\n".utf8)
        let hello = records(hello("mc.yandex.com", padding: 300))
        for (whole, read) in [(request, ServerName.inStream), (hello, ServerName.inStream), (try example("rfc9001"), ServerName.inDatagrams)] {
            for cut in stride(from: 1, to: whole.count, by: 7) {
                var starts = ConnectionStarts()
                let id = UUID()
                let first = read(starts.add(whole.prefix(cut), at: 0, of: id))
                // Only the new bytes, or everything again from the start: both lead to the name.
                #expect(read(starts.add(whole.dropFirst(cut), at: cut, of: id)) == read(whole), "\(cut)")
                #expect(read(starts.add(whole, at: 0, of: id)) == read(whole))
                #expect(first == .incomplete || first == read(whole), "\(cut)")
                starts.forget(id)
                #expect(starts.count == 0)
            }
        }
        var starts = ConnectionStarts(limit: 2)
        let ids = [UUID(), UUID(), UUID()]
        for id in ids { _ = starts.add(Data([1]), at: 0, of: id) }
        #expect(starts.count == 2)
        #expect(starts.add(Data([2]), at: 1, of: ids[2]) == Data([1, 2]))
        #expect(starts.add(Data([9]), at: 7, of: ids[2]) == Data([1, 2]), "a gap")
    }

    @Test func readsTheNameInAWebRequest() {
        func read(_ text: String) -> ServerName.Reading { ServerName.inStream(Data(text.utf8)) }
        #expect(read("GET / HTTP/1.1\r\nAccept: */*\r\nHost: Example.com:80\r\n\r\n") == .name("example.com"))
        #expect(read("POST /a HTTP/1.1\r\nhost:example.com\r\n") == .name("example.com"))
        #expect(read("GET / HTTP/1.1\r\nHost: exam") == .incomplete)
        #expect(read("GET / HTTP/1.1\r\nAccept: */*\r\n\r\nHost: example.com\r\n") == .none)
        #expect(read("GET / HTTP/1.1\r\nHost: 192.0.2.1\r\n\r\n") == .none)
        #expect(read("SSH-2.0-OpenSSH\r\n") == .none)
        #expect(read("\u{1}\u{2}\u{3}") == .none)
    }

    // MARK: QUIC

    private func example(_ name: String) throws -> Data {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Examples/\(name).hex")
        let digits = Array(try String(contentsOf: file, encoding: .utf8))
        return Data(stride(from: 0, to: digits.count - 1, by: 2).map { UInt8(String(digits[$0...($0 + 1)]), radix: 16)! })
    }

    /// The example packets in the standards for version 1 (RFC 9001, A.2) and version 2 (RFC 9369, A.2).
    @Test(arguments: ["rfc9001", "rfc9369"])
    func readsTheNameInAPacket(_ name: String) throws {
        let packet = try example(name)
        #expect(packet.count == 1200)
        #expect(ServerName.inDatagrams(packet) == .name("example.com"))
        #expect(ServerName.inDatagrams(packet + [0, 0, 0]) == .name("example.com"))
        #expect(ServerName.inDatagrams(packet.prefix(700)) == .incomplete)
        var damaged = packet
        damaged[600] ^= 1
        #expect(ServerName.inDatagrams(damaged) == .none)
    }

    @Test func leavesOtherPacketsAlone() {
        #expect(ServerName.inDatagrams(Data()) == .incomplete)
        #expect(ServerName.inDatagrams(Data([0x40, 1, 2, 3])) == .none)
        #expect(ServerName.inDatagrams(Data([0xc0, 0, 0, 0, 9, 0, 0, 0])) == .none)
    }

    /// The filter runs as root and reads whatever an app sends.
    @Test func survivesNonsense() throws {
        var random = SystemRandomNumberGenerator()
        let starts = [records(hello("example.com", padding: 100)), Data("GET / HTTP/1.1\r\nHost: example.com\r\n\r\n".utf8), try example("rfc9001")]
        for _ in 0..<5_000 {
            for start in starts {
                var data = start
                for _ in 0..<3 { data[Int.random(in: 0..<data.count, using: &random)] = .random(in: 0...255, using: &random) }
                data = data.prefix(Int.random(in: 0...data.count, using: &random))
                _ = ServerName.inStream(data)
                _ = ServerName.inDatagrams(data)
            }
        }
    }
}
