import Foundation

/// The first bytes of connections whose site name is not complete yet. macOS can hand them over in pieces, each with the
/// place where it belongs, and a name can be cut in two.
public struct ConnectionStarts: Sendable {
    private var starts: [(id: UUID, data: Data)] = []
    /// A connection that closes halfway never asks again, so the oldest ones make room.
    private let limit: Int

    public init(limit: Int = 200) { self.limit = limit }

    public var count: Int { starts.count }

    /// Everything known of the connection so far, with the new piece in its place. Nil when what came before is gone:
    /// asking for more would not bring it back, and the connection would wait forever.
    public mutating func add(_ piece: Data, at offset: Int, of id: UUID) -> Data? {
        let index = starts.firstIndex { $0.id == id }
        let known = index.map { starts[$0].data } ?? Data()
        // Pieces can repeat what came before.
        guard offset >= 0, offset <= known.count else { return nil }
        let end = offset + piece.count
        let data = Data((known.prefix(offset) + piece + (end < known.count ? known.dropFirst(end) : Data())).prefix(ServerName.maxBytes))
        if let index {
            starts[index].data = data
        } else {
            if starts.count >= limit { starts.removeFirst() }
            starts.append((id, data))
        }
        return data
    }

    public mutating func forget(_ id: UUID) { starts.removeAll { $0.id == id } }
}
