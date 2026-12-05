import Foundation
import MacDoctorCore
import Observation

/// What MacDoctor removed lately, kept on this Mac only, and the way to put Trash items back.
@Observable
@MainActor
final class HistoryStore {
    static let shared = HistoryStore()

    private(set) var log = ActionLog.load()
    var message: String?

    private var isEnabled: Bool {
        UserDefaults.standard.object(forKey: "keepHistory") as? Bool ?? true
    }

    func record(
        page: String, kind: ActionEntry.Kind, count: Int, bytes: Int64, names: [String],
        moves: [ActionEntry.Move] = []
    ) {
        guard isEnabled else {
            return
        }

        log.record(
            ActionEntry(
                date: Date(), page: page, kind: kind, count: count, bytes: bytes,
                names: Array(names.prefix(3)), moves: moves))
        log.save()
    }

    func clear() {
        log.clear()
        log.save()
    }

    func restorable(_ entry: ActionEntry) -> [ActionEntry.Move] {
        ActionLog.restorable(entry.moves) { FileManager.default.fileExists(atPath: $0) }
    }

    func putBack(_ entry: ActionEntry) {
        let moves = restorable(entry)
        var restored: [ActionEntry.Move] = []

        for move in moves {
            do {
                try FileManager.default.moveItem(
                    at: URL(fileURLWithPath: move.trashed),
                    to: URL(fileURLWithPath: move.original))
                restored.append(move)
            } catch {
                Log.trash.error(
                    "Could not put back: \(error.localizedDescription, privacy: .public)")
            }
        }

        log.markRestored(entry.id, moves: restored)
        log.save()
        message =
            restored.count == moves.count
            ? "Put back \(counted(restored.count, "item"))."
            : "Put back \(restored.count) of \(moves.count). The rest could not be moved."
    }
}

extension ActionLog {
    private static var fileURL: URL {
        URL.applicationSupportDirectory.appending(path: "MacDoctor/history.json")
    }

    static func load() -> ActionLog {
        let decoder = JSONDecoder()

        return (try? decoder.decode(ActionLog.self, from: Data(contentsOf: fileURL)))
            ?? ActionLog()
    }

    func save() {
        try? FileManager.default.createDirectory(
            at: Self.fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(self).write(to: Self.fileURL, options: .atomic)
    }
}
