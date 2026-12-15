import Foundation

/// The validated IP ranges of every supported country.
public struct CountryDatabase: Equatable, Sendable {
    public struct Ranges: Equatable, Sendable {
        public var v4: CIDRTable<IPv4>
        public var v6: CIDRTable<IPv6>

        public init(v4: CIDRTable<IPv4>, v6: CIDRTable<IPv6>) {
            self.v4 = v4
            self.v6 = v6
        }
    }

    public struct Corrupt: Error, CustomStringConvertible {
        public let description: String
    }

    public var updated: Date
    public var ranges: [Country: Ranges]

    public init(updated: Date, ranges: [Country: Ranges]) {
        self.updated = updated
        self.ranges = ranges
    }

    // MARK: File format
    // A header with the date, one "[RU 4]" or "[RU 6]" section per list, and an end marker that proves the file is complete.

    private static let header = "ruzzhound-database 1 "
    private static let footer = "end"

    public func serialized() -> String {
        var lines = [Self.header + String(Int(updated.timeIntervalSince1970))]
        for country in Country.allCases {
            guard let ranges = ranges[country] else { continue }
            lines.append("[\(country.rawValue) 4]")
            lines += ranges.v4.blocks.map(\.description)
            lines.append("[\(country.rawValue) 6]")
            lines += ranges.v6.blocks.map(\.description)
        }
        lines.append(Self.footer)
        return lines.joined(separator: "\n") + "\n"
    }

    public init(serialized text: String) throws {
        var lines = text.split(separator: "\n")[...]
        guard let first = lines.popFirst(), first.hasPrefix(Self.header),
              let seconds = Int(first.dropFirst(Self.header.count))
        else { throw Corrupt(description: "bad header") }
        guard let last = lines.popLast(), last == Self.footer else {
            throw Corrupt(description: "the file is incomplete")
        }

        var sections: [Substring: [Substring]] = [:]
        var current: Substring?
        for line in lines {
            if line.hasPrefix("["), line.hasSuffix("]") {
                current = line
                sections[line] = []
            } else if let current {
                sections[current]!.append(line)
            } else {
                throw Corrupt(description: "range outside a section")
            }
        }

        var ranges: [Country: Ranges] = [:]
        for country in Country.allCases {
            guard let v4 = sections["[\(country.rawValue) 4]"], let v6 = sections["[\(country.rawValue) 6]"] else {
                throw Corrupt(description: "\(country.name) is missing")
            }
            ranges[country] = Ranges(
                v4: try ZoneFile.parseIPv4(v4.joined(separator: "\n")),
                v6: v6.isEmpty && country.mayLackIPv6
                    ? CIDRTable() : try ZoneFile.parseIPv6(v6.joined(separator: "\n")))
        }
        self.init(updated: Date(timeIntervalSince1970: TimeInterval(seconds)), ranges: ranges)
    }

    public init(contentsOf url: URL) throws {
        try self.init(serialized: String(contentsOf: url, encoding: .utf8))
    }

    /// Writes a temporary file, then renames it over the old one, so a crash leaves either the old or the new database.
    public func write(to url: URL) throws {
        try Data(serialized().utf8).write(to: url, options: .atomic)
    }
}
