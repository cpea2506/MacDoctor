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

    @Test func uptimeCountsDays() {
        let now = Date(timeIntervalSince1970: 20 * 86_400)
        #expect(DoctorChecks.uptime(from: "{ sec = 0, usec = 0 }", now: now).0 == .warn)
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
            + "*\t*\t6GX8KVTR9H\tcom.twingate.tunnel (1/2)\tTwingate\t[activated enabled]\n"
            + "\t\tW5364U7YZB\tio.tailscale.ext (1/2)\tTailscale Network Extension\t[terminated waiting to uninstall on reboot]\n"
        #expect(DoctorChecks.extensionsWaitingForRestart(output) == ["Tailscale Network Extension"])
        #expect(
            DoctorChecks.pendingRemovals(output) == (
                .warn, "Tailscale Network Extension waits for a restart"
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
        #expect(
            DoctorChecks.downloadHistory("512\t/x/QuarantineEventsV2").1.hasPrefix("under 1 MB"))
        #expect(DoctorChecks.downloadHistory("20480\t/x/Q") == (.ok, "20 MB of download history"))
        #expect(DoctorChecks.downloadHistory("102400\t/x/Q").0 == .warn)
        #expect(DoctorChecks.downloadHistory("du: /x/Q: No such file or directory").0 == .skipped)
    }
}
