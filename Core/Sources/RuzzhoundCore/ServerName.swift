import CommonCrypto
import CryptoKit
import Foundation

/// Reads the site name an app gives at the start of a connection, for apps that do not tell macOS. Encrypted web
/// connections begin with a hello that carries the name in the open, and that hello is all this looks at. Nothing is kept
/// but the name, and nothing that is encrypted with a secret is opened.
public enum ServerName {
    public enum Reading: Equatable, Sendable {
        case name(String)
        /// So far it is the start of a hello. More bytes will tell.
        case incomplete
        /// No name here, and more bytes will not help.
        case none
    }

    /// Larger than any real hello.
    public static let maxBytes = 16_384

    // MARK: TCP

    /// `data` is the start of what the app sends: a TLS hello, or a web request that is not encrypted.
    public static func inStream(_ data: Data) -> Reading {
        let bytes = [UInt8](data.prefix(maxBytes))
        guard let first = bytes.first else { return .incomplete }
        return first == 0x16 ? inTLS(bytes) : inHTTP(bytes)
    }

    private static func inTLS(_ bytes: [UInt8]) -> Reading {
        // A hello can be cut into several records.
        var input = Cursor(bytes[...]), hello: [UInt8] = []
        while let type = input.byte() {
            guard type == 0x16 else { return .none }
            guard let version = input.byte() else { return .incomplete }
            guard version == 3 else { return .none }
            guard input.byte() != nil, let length = input.number(2) else { return .incomplete }
            hello += input.upTo(length)
            let reading = inHello(hello)
            if reading != .incomplete { return reading }
        }
        return .incomplete
    }

    private static func inHTTP(_ bytes: [UInt8]) -> Reading {
        // The method comes first: GET, POST and so on.
        let method = bytes.prefix { (65...90).contains($0) }
        guard (1...10).contains(method.count) else { return .none }
        if bytes.count > method.count, bytes[method.count] != UInt8(ascii: " ") { return .none }
        var lines = bytes.split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: false)
        let last = lines.removeLast()  // may go on in the next bytes
        for line in lines.dropFirst() {
            if line.isEmpty || line.elementsEqual([13]) { return .none }  // the end of the header
            // Only the start of each line is compared. The other lines, cookies for example, are not read.
            guard line.count > 5, zip(line, "host:".utf8).allSatisfy({ $0 == $1 || $0 | 0x20 == $1 }) else { continue }
            let host = String(decoding: line.dropFirst(5), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            return name(Array(host.prefix { $0 != ":" }.utf8))
        }
        return last.count > 8_192 ? .none : .incomplete
    }

    // MARK: The hello, the same in TCP and QUIC

    private static func inHello(_ bytes: [UInt8]) -> Reading {
        guard let type = bytes.first else { return .incomplete }
        guard type == 1 else { return .none }
        var input = Cursor(bytes[1...])
        guard let length = input.number(3) else { return .incomplete }
        let isWhole = input.rest.count >= length
        var body = Cursor(input.upTo(length))
        // Version and random, session, ciphers, compression.
        guard body.take(34) != nil, body.block(1) != nil, body.block(2) != nil, body.block(1) != nil, body.number(2) != nil
        else { return isWhole ? .none : .incomplete }
        while let kind = body.number(2), let content = body.block(2) {
            guard kind == 0 else { continue }
            var list = Cursor(content)
            guard list.number(2) != nil, list.byte() == 0, let host = list.block(2) else { return .none }
            return name(Array(host))
        }
        return isWhole ? .none : .incomplete
    }

    /// Only what can be a site name. An address says nothing new.
    private static func name(_ bytes: [UInt8]) -> Reading {
        let isName = (1...253).contains(bytes.count) && bytes.allSatisfy {
            (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 45 || $0 == 46 || $0 == 95
        }
        let text = String(decoding: bytes, as: UTF8.self)
        return isName && IPAddress(text) == nil ? .name(text.lowercased()) : .none
    }

    // MARK: QUIC, the web over UDP

    /// `data` is the first packets the app sends, one after the other. The key for them is made from a number in the
    /// packet itself and a constant in the standard (RFC 9001, section 5.2), so every device on the way can read them too.
    public static func inDatagrams(_ data: Data) -> Reading {
        let bytes = [UInt8](data.prefix(maxBytes))
        var input = Cursor(bytes[...]), pieces: [Int: [UInt8]] = [:], foundHello = false
        while let first = input.rest.first {
            if first == 0 {  // filling between packets
                _ = input.byte()
                continue
            }
            guard first & 0xc0 == 0xc0 else { break }  // not a long header, so the hello is over
            let start = input.rest.startIndex
            _ = input.byte()
            guard let number = input.number(4) else { return .incomplete }
            guard let version = Version(number: number) else { return .none }
            guard let destination = input.block(1), input.block(1) != nil else { return .incomplete }
            let kind = Int(first >> 4) & 3
            if kind == version.retry { return .none }
            if kind == version.initial {
                guard let tokenLength = input.variable(), input.take(tokenLength) != nil else { return .incomplete }
            }
            guard let length = input.variable() else { return .incomplete }
            let numberAt = input.rest.startIndex
            guard input.take(length) != nil else { return .incomplete }
            guard kind == version.initial else { continue }
            guard let content = version.open(bytes[start..<(numberAt + length)], numberAt: numberAt, destination: destination),
                  collect(content, into: &pieces)
            else { return .none }
            foundHello = true
        }
        guard foundHello else { return bytes.isEmpty ? .incomplete : .none }

        // Browsers shuffle the pieces of the hello on purpose.
        var hello: [UInt8] = []
        for (offset, piece) in pieces.sorted(by: { $0.key < $1.key }) {
            guard offset <= hello.count else { break }
            hello += piece.dropFirst(hello.count - offset)
        }
        return inHello(hello)
    }

    /// Finds the pieces of the hello between filling and pings. False when there is something that does not belong there.
    private static func collect(_ content: [UInt8], into pieces: inout [Int: [UInt8]]) -> Bool {
        var input = Cursor(content[...])
        while let frame = input.byte() {
            switch frame {
            case 0, 1: continue
            case 6:
                guard let offset = input.variable(), offset <= maxBytes, let length = input.variable(),
                      let piece = input.take(length)
                else { return false }
                if piece.count > pieces[offset]?.count ?? -1 { pieces[offset] = Array(piece) }
            default: return false
            }
        }
        return true
    }

    private struct Version {
        let salt: [UInt8]
        let label: String
        /// The numbers of two kinds of packets. They differ between the versions.
        let initial: Int
        let retry: Int

        init?(number: Int) {
            switch number {
            case 1:
                salt = [
                    0x38, 0x76, 0x2c, 0xf7, 0xf5, 0x59, 0x34, 0xb3, 0x4d, 0x17, 0x9a, 0xe6, 0xa4, 0xc8, 0x0c, 0xad,
                    0xcc, 0xbb, 0x7f, 0x0a,
                ]
                label = "quic"
                initial = 0
                retry = 3
            case 0x6b33_43cf:  // version 2, RFC 9369
                salt = [
                    0x0d, 0xed, 0xe3, 0xde, 0xf7, 0x00, 0xa6, 0xdb, 0x81, 0x93, 0x81, 0xbe, 0x6e, 0x26, 0x9d, 0xcb,
                    0xf9, 0xbd, 0x2e, 0xd9,
                ]
                label = "quicv2"
                initial = 1
                retry = 0
            default: return nil
            }
        }

        func open(_ packet: ArraySlice<UInt8>, numberAt: Int, destination: ArraySlice<UInt8>) -> [UInt8]? {
            guard packet.endIndex - numberAt >= 4 + 16 else { return nil }
            let shared = HKDF<SHA256>.extract(inputKeyMaterial: SymmetricKey(data: Array(destination)), salt: salt)
            let secret = Self.expand(SymmetricKey(data: shared), "client in", 32)
            let key = Self.expand(secret, label + " key", 16)
            var nonce = Self.expand(secret, label + " iv", 12).withUnsafeBytes { [UInt8]($0) }
            guard let mask = Self.encrypt(packet[(numberAt + 4)..<(numberAt + 20)], Self.expand(secret, label + " hp", 16))
            else { return nil }

            var header = Array(packet[..<numberAt])
            header[0] ^= mask[0] & 0x0f
            let numberLength = Int(header[0] & 3) + 1
            for index in 0..<numberLength {
                let byte = packet[numberAt + index] ^ mask[index + 1]
                header.append(byte)
                nonce[12 - numberLength + index] ^= byte
            }
            let sealed = Array(packet[(numberAt + numberLength)...])
            guard sealed.count >= 16, let iv = try? AES.GCM.Nonce(data: nonce),
                  let box = try? AES.GCM.SealedBox(nonce: iv, ciphertext: sealed.dropLast(16), tag: sealed.suffix(16)),
                  let content = try? AES.GCM.open(box, using: key, authenticating: header)
            else { return nil }
            return [UInt8](content)
        }

        private static func expand(_ secret: SymmetricKey, _ label: String, _ length: Int) -> SymmetricKey {
            let label = Array(("tls13 " + label).utf8)
            let info = [UInt8(length >> 8), UInt8(length & 0xff), UInt8(label.count)] + label + [0]
            return HKDF<SHA256>.expand(pseudoRandomKey: secret, info: info, outputByteCount: length)
        }

        /// One block of plain AES, which CryptoKit does not offer.
        private static func encrypt(_ block: ArraySlice<UInt8>, _ key: SymmetricKey) -> [UInt8]? {
            let block = Array(block)
            var output = [UInt8](repeating: 0, count: 16)
            var moved = 0
            let status = key.withUnsafeBytes { key in
                CCCrypt(
                    CCOperation(kCCEncrypt), CCAlgorithm(kCCAlgorithmAES), CCOptions(kCCOptionECBMode),
                    key.baseAddress, key.count, nil, block, block.count, &output, output.count, &moved)
            }
            return status == kCCSuccess && moved == 16 ? output : nil
        }
    }
}

/// Reads forward and never past the end.
private struct Cursor {
    private(set) var rest: ArraySlice<UInt8>

    init(_ bytes: ArraySlice<UInt8>) { rest = bytes }

    mutating func byte() -> UInt8? { rest.popFirst() }

    mutating func take(_ count: Int) -> ArraySlice<UInt8>? { count >= 0 && rest.count >= count ? upTo(count) : nil }

    mutating func upTo(_ count: Int) -> ArraySlice<UInt8> {
        let taken = rest.prefix(count)
        rest = rest.dropFirst(count)
        return taken
    }

    mutating func number(_ size: Int) -> Int? { take(size)?.reduce(0) { $0 << 8 | Int($1) } }

    /// A length of `size` bytes, then that many bytes.
    mutating func block(_ size: Int) -> ArraySlice<UInt8>? { number(size).flatMap { take($0) } }

    /// QUIC's own number format: the first two bits say how long it is.
    mutating func variable() -> Int? {
        guard let first = rest.first else { return nil }
        let size = 1 << Int(first >> 6)
        // The two bits are not part of the number. Taken off first, or eight bytes would not fit.
        rest[rest.startIndex] = first & 0x3f
        return number(size)
    }
}
