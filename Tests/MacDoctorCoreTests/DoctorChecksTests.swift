import Foundation
import MacDoctorCore
import Testing

struct DoctorChecksTests {
    @Test func brewDoctorCountsWarnings() {
        #expect(DoctorChecks.brewDoctor("Your system is ready to brew.").0 == .ok)
        let text = "Warning: one\n\nWarning: two\n"
        #expect(DoctorChecks.brewDoctor(text).1 == "2 warnings")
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

    @Test func volumeVerificationIsReadFromDiskutilText() {
        let ok = "The volume /dev/rdisk3s1 appears to be OK\nFile system check exit code is 0"
        #expect(DoctorChecks.volume(ok) == (.ok, "No problems found"))
        #expect(DoctorChecks.volume("The volume was found to be corrupt").0 == .critical)
        #expect(DoctorChecks.volume("").0 == .skipped)
    }

    @Test func fixesRunTheCommandsTheyDescribe() throws {
        func fix(_ id: String) throws -> CheckFix {
            try #require(DoctorChecks.all.first { $0.id == id }?.fix)
        }

        #expect(try fix("snapshots").command == DoctorChecks.thinSnapshotsCommand)
        #expect(try fix("snapshots").needsAdmin)
        #expect(try fix("spotlight").command == "/usr/bin/mdutil -i on /")
        #expect(try fix("spotlight").kind == nil)
        #expect(try !fix("quarantine").needsAdmin)
        #expect(try fix("quarantine").command.hasPrefix("/usr/bin/sqlite3 '"))
        #expect(try fix("quarantine").command.contains("DELETE FROM LSQuarantineEvent"))
    }
}
