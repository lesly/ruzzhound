import Foundation

public struct BlockedEvent: Codable, Equatable, Sendable, Identifiable {
    /// A connection is stopped before it opens. A packet is stopped on the wire, with no known app.
    public enum Kind: String, Codable, Sendable { case connection, packet }

    public var id: Int
    public var kind: Kind
    public var date: Date
    public var app: String?
    /// Where the app is on disk, so the interface can show its icon.
    public var appPath: String?
    /// The site name, when macOS knows it or the app gives it at the start of the connection.
    public var host: String?
    public var address: String
    /// Missing for a propaganda site, and when the user blocked the app itself, wherever it connects to.
    public var country: Country?
    /// The propaganda network that the site belongs to. Only when the user blocks those and the country is no reason.
    public var network: String?
    public var transport: UInt8
    public var port: UInt16?
    /// Blocked because of the site name, while the address is not in a list.
    public var isByName: Bool?
    /// For packets: at least one of them carried content. Missing in logs from older versions.
    public var carriedData: Bool?
    /// The account on this Mac that the app ran in. Missing for packets, and in logs from 1.0.3 and older.
    public var user: UInt32?
    /// Identical blocks within a minute share one row.
    public var count = 1

    public init(
        id: Int = 0, kind: Kind, date: Date = Date(), app: String? = nil, appPath: String? = nil,
        host: String? = nil, address: String, country: Country?, network: String? = nil,
        transport: UInt8, port: UInt16? = nil, isByName: Bool? = nil, carriedData: Bool? = nil,
        user: UInt32? = nil
    ) {
        self.id = id
        self.kind = kind
        self.date = date
        self.app = app
        self.appPath = appPath
        self.host = host
        self.address = address
        self.country = country
        self.network = network
        self.transport = transport
        self.port = port == 0 ? nil : port  // macOS reports 0 for protocols without ports, such as ping
        self.isByName = isByName
        self.carriedData = carriedData
        self.user = user
    }

    /// People see what their own apps did, plus macOS itself (accounts below 500) and packets, which have no known app.
    func isVisible(to account: UInt32) -> Bool { user.map { $0 < 500 || $0 == account } ?? true }

    public var transportName: String {
        switch transport {
        case 1, 58: "ICMP"
        case 6: "TCP"
        case 17: "UDP"
        default: "IP \(transport)"
        }
    }

    /// The protocol and its port. Logs from 1.0.0 hold port 0 for pings, which have no port.
    public var protocolLabel: String {
        guard let port, port != 0 else { return transportName }
        return "\(transportName) \(port)"
    }

    /// The app's name. Tools without a window, such as curl, are marked, because their names mean nothing to most people.
    public var appLabel: String? {
        guard let app else { return nil }
        let isTool = appPath.map { !$0.hasSuffix(".app") } ?? false
        return isTool ? "\(app) (command line tool)" : app
    }

    /// The site name if there is one, otherwise the address.
    public var destination: String { host ?? address }

    /// What the connection was most likely for, judged by its port. The content is never read.
    public var purpose: String {
        switch (transport, port) {
        case (1, _), (58, _): "Network test (ping)"
        case (_, 443): "Web, encrypted"
        case (6, 80), (6, 8080): "Web, not encrypted"
        case (_, 53): "Name lookup"
        case (_, 853): "Name lookup, encrypted"
        case (6, 25), (6, 465), (6, 587): "Sending email"
        case (6, 110), (6, 143), (6, 993), (6, 995): "Reading email"
        case (6, 5222), (6, 5223): "Messages"
        case (17, 123): "Clock check"
        case (6, 21), (6, 22): "File transfer or remote login"
        default: "Other"
        }
    }

    /// The user blocked the app itself.
    public var isAppBlock: Bool { country == nil && network == nil }

    public var countryLabel: String {
        guard let country else { return network ?? "Any, app blocked" }
        return isByName == true ? "\(country.name), by name" : country.name
    }

    /// What became of it, in plain words.
    public var outcome: String {
        switch (kind, carriedData) {
        case (.connection, _): "Nothing was sent"
        case (.packet, true?): "Cut off while sending data"
        case (.packet, _): "Cut off"
        }
    }

    fileprivate func isRepeat(of other: BlockedEvent) -> Bool {
        kind == other.kind && app == other.app && host == other.host && address == other.address && transport == other.transport
            && country == other.country && network == other.network && port == other.port && user == other.user && abs(date.timeIntervalSince(other.date)) < BlockLog.mergeWindow
    }
}

extension Sequence where Element == BlockedEvent {
    /// The connection that a row of packets most likely belongs to, by the id of that row. Packets carry no app name, but a
    /// first packet can leave while the connection filter still decides, and then one attempt gives two rows, in any order.
    /// Rows stay out when two apps tried the same address at that time.
    public func likelySources() -> [Int: BlockedEvent] {
        let connections = Dictionary(grouping: filter { $0.kind == .connection && $0.app != nil }, by: \.address)
        var sources: [Int: BlockedEvent] = [:]
        for packet in self where packet.kind == .packet && packet.app == nil {
            func distance(_ other: BlockedEvent) -> TimeInterval { abs(other.date.timeIntervalSince(packet.date)) }
            let matches = (connections[packet.address] ?? []).filter {
                $0.transport == packet.transport && $0.port == packet.port && distance($0) < BlockLog.mergeWindow
            }
            guard Set(matches.map { $0.appPath ?? $0.app }).count == 1 else { continue }
            sources[packet.id] = matches.min { distance($0) < distance($1) }
        }
        return sources
    }
}

/// Blocked events and today's totals, kept for 7 days and at most 1,000 rows.
public struct BlockLog: Codable, Equatable, Sendable {
    public static let maxEvents = 1000
    public static let maxAge: TimeInterval = 7 * 24 * 60 * 60
    static let mergeWindow: TimeInterval = 60

    /// Newest last.
    public private(set) var events: [BlockedEvent] = []
    private var day = ""
    private var connections = 0
    private var packets = 0
    private var nextID = 1

    public init() {}

    public mutating func record(_ event: BlockedEvent, calendar: Calendar = .current) {
        let today = Self.dayName(event.date, calendar)
        if today != day {
            day = today
            connections = 0
            packets = 0
        }
        switch event.kind {
        case .connection: connections += 1
        case .packet: packets += 1
        }

        if let index = events.suffix(50).lastIndex(where: { event.isRepeat(of: $0) }) {
            events[index].count += 1
            if event.carriedData == true { events[index].carriedData = true }
            return
        }
        var event = event
        event.id = nextID
        nextID += 1
        events.append(event)
        trim(now: event.date)
    }

    public func today(now: Date = Date(), calendar: Calendar = .current) -> (connections: Int, packets: Int) {
        day == Self.dayName(now, calendar) ? (connections, packets) : (0, 0)
    }

    /// Returns true if it removed anything.
    @discardableResult
    public mutating func trim(now: Date = Date()) -> Bool {
        let before = events.count
        events.removeAll { now.timeIntervalSince($0.date) > Self.maxAge }
        if events.count > Self.maxEvents { events.removeFirst(events.count - Self.maxEvents) }
        return events.count != before
    }

    public func events(for account: UInt32) -> [BlockedEvent] { events.filter { $0.isVisible(to: account) } }

    /// Forgets every row this account can see, and today's totals. IDs keep growing so the interface never confuses old
    /// and new rows.
    public mutating func clear(for account: UInt32) {
        events.removeAll { $0.isVisible(to: account) }
        connections = 0
        packets = 0
    }

    private static func dayName(_ date: Date, _ calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return "\(parts.year!)-\(parts.month!)-\(parts.day!)"
    }
}
