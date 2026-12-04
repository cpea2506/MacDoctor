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

    @Test func storageWarnsBelowTenPercentFree() {
        func df(freeKB: Int) -> String {
            "Filesystem 1024-blocks Used Available Capacity Mounted on\n/dev/disk3s5 1000000 0 \(freeKB) 0% /System/Volumes/Data"
        }
        #expect(DoctorChecks.storage(df(freeKB: 500_000)).0 == .ok)
        #expect(DoctorChecks.storage(df(freeKB: 90_000)).0 == .warn)
        #expect(DoctorChecks.storage(df(freeKB: 40_000)).0 == .critical)
        #expect(DoctorChecks.storage("").0 == .skipped)
    }

    @Test func snapshotsAreCountedNeverAlarming() {
        let none = "Snapshots for disk /:\n"
        let two =
            "Snapshots for disk /:\ncom.apple.TimeMachine.2026-12-01-1.local\ncom.apple.TimeMachine.2026-12-02-1.local\n"
        #expect(DoctorChecks.snapshots(none) == (.ok, "None"))
        #expect(DoctorChecks.snapshots(two).1.hasPrefix("2 held"))
        #expect(DoctorChecks.snapshots(two).0 == .ok)
        #expect(DoctorChecks.snapshots("").0 == .skipped)
    }
}
