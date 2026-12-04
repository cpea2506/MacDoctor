import Foundation
import MacDoctorCore
import Testing

struct DoctorChecksTests {
    @Test func brewDoctorCountsWarnings() {
        #expect(DoctorChecks.brewDoctor("Your system is ready to brew.").0 == .ok)
        let text = "Warning: one\n\nWarning: two\n"
        #expect(DoctorChecks.brewDoctor(text).1 == "2 warnings")
    }

    @Test func outdatedListsNames() {
        #expect(DoctorChecks.outdated("").0 == .ok)
        #expect(DoctorChecks.outdated("git\nnode\n").1 == "2 outdated: git, node")
    }

    @Test func batteryReadsHealth() {
        let text = "Cycle Count: 1200\nCondition: Normal\nMaximum Capacity: 78%"
        #expect(DoctorChecks.battery(text) == (.warn, "Normal · 1200 cycles · 78% capacity"))
        #expect(DoctorChecks.battery("Power: none").0 == .skipped)
    }

    @Test func uptimeCountsDays() {
        let now = Date(timeIntervalSince1970: 20 * 86_400)
        #expect(DoctorChecks.uptime(from: "{ sec = 0, usec = 0 }", now: now).0 == .warn)
    }
}
