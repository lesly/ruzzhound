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
    public var address: String
    public var country: Country
    public var transport: UInt8
    public var port: UInt16?
    /// Identical blocks within a minute share one row.
    public var count = 1

    public init(
        id: Int = 0, kind: Kind, date: Date = Date(), app: String? = nil, appPath: String? = nil,
        address: String, country: Country,
        transport: UInt8, port: UInt16? = nil
    ) {
        self.id = id
        self.kind = kind
        self.date = date
        self.app = app
        self.appPath = appPath
        self.address = address
        self.country = country
        self.transport = transport
        self.port = port
    }

    public var transportName: String {
        switch transport {
        case 1, 58: "ICMP"
        case 6: "TCP"
        case 17: "UDP"
        default: "IP \(transport)"
        }
    }

    fileprivate func isRepeat(of other: BlockedEvent) -> Bool {
        kind == other.kind && app == other.app && address == other.address && transport == other.transport
            && port == other.port && abs(date.timeIntervalSince(other.date)) < BlockLog.mergeWindow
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

    public mutating func trim(now: Date = Date()) {
        events.removeAll { now.timeIntervalSince($0.date) > Self.maxAge }
        if events.count > Self.maxEvents { events.removeFirst(events.count - Self.maxEvents) }
    }

    /// Forgets every row and today's totals. IDs keep growing so the interface never confuses old and new rows.
    public mutating func clear() {
        events = []
        connections = 0
        packets = 0
    }

    private static func dayName(_ date: Date, _ calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return "\(parts.year!)-\(parts.month!)-\(parts.day!)"
    }
}
