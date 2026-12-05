import Foundation
import MacDoctorCore
import Testing

struct ActionLogTests {
    private func entry(_ date: Date, moves: Int = 0) -> ActionEntry {
        ActionEntry(
            date: date, page: "Downloads", kind: .trash, count: moves, bytes: 10, names: ["a"],
            moves: (0..<moves).map { .init(original: "/o/\($0)", trashed: "/t/\($0)") })
    }

    @Test func keepsNewestFirstAndTrimsByCountAndAge() {
        var log = ActionLog()
        let start = Date(timeIntervalSince1970: 1_000_000)

        for index in 0..<(ActionLog.maxEntries + 5) {
            log.record(entry(start.addingTimeInterval(Double(index))), now: start)
        }

        #expect(log.entries.count == ActionLog.maxEntries)
        #expect(log.entries[0].date > log.entries[1].date)

        let later = start.addingTimeInterval(61 * 86_400)
        log.record(entry(later), now: later)
        #expect(log.entries.count == 1)
    }

    @Test func capsTheMovesKeptForPuttingBack() {
        var log = ActionLog()
        log.record(entry(Date(), moves: 30))
        #expect(log.entries[0].moves.count == ActionLog.maxMoves)
    }

    @Test func restoresOnlyWhatIsInTheTrashAndHasAFreeSpot() {
        let moves = [
            ActionEntry.Move(original: "/o/free", trashed: "/t/free"),
            ActionEntry.Move(original: "/o/taken", trashed: "/t/taken"),
            ActionEntry.Move(original: "/o/gone", trashed: "/t/gone"),
        ]
        let existing: Set<String> = ["/t/free", "/t/taken", "/o/taken"]
        #expect(ActionLog.restorable(moves, exists: existing.contains) == [moves[0]])
    }

    @Test func forgetsRestoredMoves() {
        var log = ActionLog()
        log.record(entry(Date(), moves: 2))
        let first = log.entries[0].moves[0]
        log.markRestored(log.entries[0].id, moves: [first])
        #expect(log.entries[0].moves.count == 1)
    }
}
