import Foundation

/// One thing MacDoctor removed, with where each Trash item can be found again.
public struct ActionEntry: Codable, Sendable, Equatable, Identifiable {
    /// Whether the removal can be undone from the Trash.
    public enum Kind: String, Codable, Sendable {
        case trash
        case delete
    }

    /// An item in the Trash and the place it came from.
    public struct Move: Codable, Sendable, Equatable {
        public let original: String
        public let trashed: String

        public init(original: String, trashed: String) {
            self.original = original
            self.trashed = trashed
        }
    }

    public let id: UUID
    public let date: Date
    /// The page the action started on.
    public let page: String
    public let kind: Kind
    public let count: Int
    public let bytes: Int64
    /// A few names for the list, since the full set of paths is only kept for putting back.
    public let names: [String]
    public var moves: [Move]

    public init(
        id: UUID = UUID(), date: Date, page: String, kind: Kind, count: Int, bytes: Int64,
        names: [String], moves: [Move] = []
    ) {
        self.id = id
        self.date = date
        self.page = page
        self.kind = kind
        self.count = count
        self.bytes = bytes
        self.names = names
        self.moves = moves
    }
}

/// A short history of removals, so the user can see what happened and put Trash items back.
/// It is trimmed by count and age.
public struct ActionLog: Codable, Sendable, Equatable {
    public static let maxEntries = 200
    public static let maxAge: TimeInterval = 60 * 86_400
    /// Past this many items an entry still lists them, but only these can be put back.
    public static let maxMoves = 20

    /// Newest first.
    public private(set) var entries: [ActionEntry] = []

    public init() {}

    public mutating func record(_ entry: ActionEntry, now: Date = Date()) {
        var entry = entry
        entry.moves = Array(entry.moves.prefix(Self.maxMoves))
        entries.insert(entry, at: 0)
        entries = Array(
            entries.filter { now.timeIntervalSince($0.date) <= Self.maxAge }
                .prefix(Self.maxEntries))
    }

    public mutating func clear() {
        entries = []
    }

    /// Keeps only the moves that were not restored, so an entry never offers the same item twice.
    public mutating func markRestored(_ id: ActionEntry.ID, moves restored: [ActionEntry.Move]) {
        guard let index = entries.firstIndex(where: { $0.id == id }) else {
            return
        }

        entries[index].moves.removeAll { restored.contains($0) }
    }

    /// Picks the moves that are safe to undo, which are the ones still in the Trash with their
    /// old place empty, so nothing is ever overwritten.
    public static func restorable(
        _ moves: [ActionEntry.Move], exists: (String) -> Bool
    ) -> [ActionEntry.Move] {
        moves.filter { exists($0.trashed) && !exists($0.original) }
    }
}
