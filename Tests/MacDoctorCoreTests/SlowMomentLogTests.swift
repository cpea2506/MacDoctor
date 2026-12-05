import Foundation
import MacDoctorCore
import Testing

struct SlowMomentLogTests {
    private func health(_ pressure: MemoryPressure) -> HealthSnapshot {
        var health = HealthSnapshot()
        health.pressure = pressure
        health.topMem = [ProcessSample(id: 1, cpu: 1, rssKB: 2_048, name: "/opt/example/Editor")]

        return health
    }

    @Test func addsOneEntryWhenHealthTurnsBad() {
        var log = SlowMomentLog()
        let start = Date(timeIntervalSince1970: 1_000_000)
        log.observe(health(.normal), now: start)
        log.observe(health(.warning), now: start.addingTimeInterval(10))
        log.observe(health(.critical), now: start.addingTimeInterval(20))
        #expect(log.moments.count == 1)
        #expect(log.moments[0].culprits.first?.hasPrefix("Editor") == true)
    }

    @Test func addsAnotherAfterRecovering() {
        var log = SlowMomentLog()
        let start = Date(timeIntervalSince1970: 1_000_000)
        log.observe(health(.warning), now: start)
        log.observe(health(.normal), now: start.addingTimeInterval(10))
        log.observe(health(.critical), now: start.addingTimeInterval(20))
        #expect(log.moments.count == 2)
        #expect(log.moments[0].isCritical)
    }

    @Test func dropsOldEntriesAndKeepsTheLimit() {
        var log = SlowMomentLog()
        var now = Date(timeIntervalSince1970: 1_000_000)

        for _ in 0..<60 {
            log.observe(health(.warning), now: now)
            log.observe(health(.normal), now: now.addingTimeInterval(1))
            now.addTimeInterval(60)
        }

        #expect(log.moments.count == SlowMomentLog.maxEntries)

        log.observe(health(.warning), now: now.addingTimeInterval(15 * 86_400))
        #expect(log.moments.count == 1)
    }
}
