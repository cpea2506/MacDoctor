import Foundation
import MacDoctorCore
import Testing

struct NudgeTrackerTests {
    private let start = Date(timeIntervalSince1970: 1_000_000)

    private func critical() -> HealthSnapshot {
        var health = HealthSnapshot()
        health.pressure = .critical
        health.topMem = [
            ProcessSample(id: 7, uid: 501, cpu: 1, rssKB: 9_000_000, name: "/x/Chrome")
        ]
        return health
    }

    @Test func ignoresShortSpikes() {
        var tracker = NudgeTracker()
        #expect(tracker.evaluate(critical(), now: start).isEmpty)
        #expect(tracker.evaluate(critical(), now: start.addingTimeInterval(60)).isEmpty)
        #expect(
            tracker.evaluate(HealthSnapshot(), now: start.addingTimeInterval(90)).isEmpty
        )
        // Pressure dropped, so the clock restarts.
        #expect(tracker.evaluate(critical(), now: start.addingTimeInterval(130)).isEmpty)
    }

    @Test func firesAfterTwoMinutesThenStaysQuiet() {
        var tracker = NudgeTracker()
        _ = tracker.evaluate(critical(), now: start)
        let first = tracker.evaluate(critical(), now: start.addingTimeInterval(125))
        #expect(first.map(\.id) == ["pressure"])
        #expect(first[0].body.contains("Chrome"))
        #expect(tracker.evaluate(critical(), now: start.addingTimeInterval(300)).isEmpty)
        #expect(
            !tracker.evaluate(critical(), now: start.addingTimeInterval(2_000)).isEmpty
        )
    }

    @Test func notesAProcessHoldingTheCPU() {
        var health = HealthSnapshot()
        health.topCPU = [
            ProcessSample(
                id: 9,
                uid: 0,
                cpu: 97,
                rssKB: 1,
                name: "/usr/libexec/mds_stores"
            )
        ]
        var tracker = NudgeTracker()
        _ = tracker.evaluate(health, now: start)
        let nudges = tracker.evaluate(health, now: start.addingTimeInterval(121))
        #expect(nudges.count == 1)
        #expect(nudges[0].body.contains("Spotlight"))
    }
}
