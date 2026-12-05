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
        #expect(
            DoctorChecks.outdated("==> Auto-updating Homebrew\n✔ Fetched\ngit\n").1
                == "1 outdated: git")
    }

    @Test func uptimeCountsDays() {
        let now = Date(timeIntervalSince1970: 20 * 86_400)
        #expect(DoctorChecks.uptime(from: "{ sec = 0, usec = 0 }", now: now).0 == .warn)
    }

    @Test func snapshotsAreCounted() {
        let none = "Snapshots for disk /:\n"
        let two =
            "Snapshots for disk /:\ncom.apple.TimeMachine.2026-12-01-1.local\ncom.apple.TimeMachine.2026-12-02-1.local\n"
        #expect(DoctorChecks.snapshots(none) == (.ok, "None"))
        let now = Date(timeIntervalSince1970: 1_796_169_600)  // 2026-12-02 00:00 UTC
        #expect(DoctorChecks.snapshots(two, now: now).1.hasPrefix("2 held"))
        #expect(DoctorChecks.snapshots(two, now: now).0 == .ok)
        #expect(DoctorChecks.snapshots("").0 == .skipped)
    }

    @Test func snapshotsOlderThanADayAreWarned() {
        let text =
            "Snapshots for disk /:\ncom.apple.TimeMachine.2026-12-01-101010.local\ncom.apple.TimeMachine.2026-12-04-1.local\n"
        let now = Date(timeIntervalSince1970: 1_796_083_200)  // 2026-12-01 00:00 UTC
        #expect(DoctorChecks.snapshotDates(text).count == 2)
        #expect(DoctorChecks.snapshots(text, now: now).0 == .ok)
        #expect(DoctorChecks.snapshots(text, now: now.addingTimeInterval(4 * 86_400)).0 == .warn)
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

    @Test func pendingRemovalsNameTheExtensionsAwaitingARestart() {
        let output =
            "--- com.apple.system_extension.network_extension\n"
            + "enabled\tactive\tteamID\tbundleID (version)\tname\t[state]\n"
            + "*\t*\tAAAAAAAAAA\tcom.example.tunnel (1/2)\tExample Tunnel\t[activated enabled]\n"
            + "\t\tBBBBBBBBBB\tio.example.vpn.ext (1/2)\tExample VPN Network Extension\t[terminated waiting to uninstall on reboot]\n"
        #expect(
            DoctorChecks.extensionsWaitingForRestart(output) == ["Example VPN Network Extension"])
        #expect(
            DoctorChecks.pendingRemovals(output) == (
                .warn, "Example VPN Network Extension waits for a restart"
            ))
        #expect(DoctorChecks.pendingRemovals("") == (.ok, "Nothing waits for a restart"))
        let two = output + output
        #expect(DoctorChecks.pendingRemovals(two).1 == "2 extensions wait for a restart")
    }

    @Test func spotlightReportsWhetherIndexingIsOn() {
        #expect(DoctorChecks.spotlight("/System/Volumes/Data:\n\tIndexing enabled.").0 == .ok)
        #expect(DoctorChecks.spotlight("/:\n\tIndexing disabled.").0 == .warn)
        #expect(DoctorChecks.spotlight("/:\n\tIndexing and searching disabled.").0 == .warn)
        #expect(DoctorChecks.spotlight("").0 == .skipped)
    }

    @Test func downloadHistoryWarnsOnlyWhenLarge() {
        #expect(DoctorChecks.downloadHistory("512\t/x/QuarantineEventsV2").0 == .ok)
        #expect(DoctorChecks.downloadHistory("20480\t/x/Q") == (.ok, "21 MB of download history"))
        #expect(DoctorChecks.downloadHistory("102400\t/x/Q").0 == .warn)
        #expect(DoctorChecks.downloadHistory("du: /x/Q: No such file or directory").0 == .skipped)
    }
}
