import Foundation
import MacDoctorCore
import Testing

struct SystemParsersTests {
    @Test func loadAverageKeepsAllThreeNumbers() {
        let text = "22:02  up 3 days,  4:12, 2 users, load averages: 1.62 2.10 1.87"
        #expect(SystemParsers.loadAverage(from: text) == "1.62 2.10 1.87")
    }

    @Test func loadAverageReadsSysctlBraces() {
        #expect(SystemParsers.loadAverage(from: "{ 3.57 3.12 3.90 }") == "3.57 3.12 3.90")
    }

    @Test func valueReadsPagesAfterLabel() {
        let text = """
            Mach Virtual Memory Statistics: (page size of 16384 bytes)
            Pages free:                               3456.
            Pages wired down:                         120000.
            """
        #expect(SystemParsers.value(after: "Pages free:", in: text) == 3_456)
        #expect(SystemParsers.value(after: "Pages wired down:", in: text) == 120_000)
    }

    @Test func megabytesUsesSixteenKilobytePages() {
        #expect(SystemParsers.megabytes(64, pageSize: 16_384) == 1)
        #expect(SystemParsers.megabytes(4_000, pageSize: 16_384) == 62)
    }

    @Test func swapReadsTotalAndUsed() {
        let text = "vm.swapusage: total = 3072.00M  used = 575.25M  free = 2496.75M  (encrypted)"
        let swap = SystemParsers.swap(from: text)
        #expect(swap.total == 3_072)
        #expect(swap.used == 575)
    }

    @Test func processesSkipHeaderAndKeepSpacedNames() {
        let text = """
              PID  %CPU    RSS COMM
              501  72.5  204800 /Applications/Web App.app/Contents/MacOS/Web App
              502   1.0    8192 /usr/libexec/foo
            """
        let samples = SystemParsers.processes(from: text)
        #expect(samples.count == 2)
        #expect(samples[0].id == 501)
        #expect(samples[0].cpu == 72.5)
        #expect(samples[0].rssKB == 204_800)
        #expect(samples[0].shortName == "Web App")
    }

    @Test func volumeParsesDfLine() {
        let text = """
            Filesystem       1024-blocks      Used  Available Capacity Mounted on
            /dev/disk3s5       971350180  39400000  930000000     5%   /System/Volumes/Data
            """
        var report = DiskReport()
        SystemParsers.parseVolume(text, into: &report)
        #expect(report.totalBytes == 971_350_180 * 1024)
        #expect(report.usedBytes == 39_400_000 * 1024)
        #expect(report.freeBytes == 930_000_000 * 1024)
        #expect(abs(report.usedFraction - 39_400_000.0 / 971_350_180.0) < 0.0001)
    }

    @Test func diskItemsSortLargestFirst() {
        let text = """
            100\t/Users/x/small
            5000\t/Users/x/Library
            250\t/Users/x/Downloads
            """
        let items = SystemParsers.diskItems(from: text)
        #expect(items.map(\.path) == ["/Users/x/Library", "/Users/x/Downloads", "/Users/x/small"])
        #expect(items.first?.bytes == Int64(5_000 * 1024))
    }

    @Test func deepItemsSkipShallowEntries() {
        let text = """
            10\t/Users/x
            20\t/Users/x/Documents
            30\t/Users/x/Library/Caches
            40\t/Users/x/Library/Caches/com.example
            """
        let items = SystemParsers.deepItems(from: text, root: "/Users/x")
        #expect(items.map(\.path) == ["/Users/x/Library/Caches/com.example", "/Users/x/Library/Caches"])
    }
}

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

struct AppAndStartupTests {
    @Test func architectureFromFileOutput() {
        #expect(AppScanner.architecture(fromFileOutput: "Mach-O universal binary [x86_64] [arm64]") == .native)
        #expect(AppScanner.architecture(fromFileOutput: "Mach-O 64-bit executable x86_64") == .intel)
        #expect(AppScanner.architecture(fromFileOutput: "") == .unknown)
    }

    @Test func lastUsedParsesMdls() {
        #expect(AppScanner.lastUsed(fromMdls: "2026-11-30 10:00:00 +0000") != nil)
        #expect(AppScanner.lastUsed(fromMdls: "(null)") == nil)
    }

    @Test func startupFlagsMissingProgram() {
        let plist: [String: Any] = ["Label": "x.y", "ProgramArguments": ["/gone/bin"]]
        let item = StartupItem.parse(plist, path: "/a/x.plist", scope: "Daemon", exists: { _ in false })
        #expect(item.status == .missing)
    }

    @Test func systemWideItemsNeedAdmin() {
        func item(_ scope: String) -> StartupItem {
            StartupItem(label: "x", scope: scope, path: "/p", program: "", status: .active)
        }
        #expect(item("Daemon").needsAdmin)
        #expect(item("Global Agent").needsAdmin)
        #expect(!item("User Agent").needsAdmin)
        #expect(!item("Login Item").needsAdmin)
    }

    @Test func adminScriptQuotesPathsAndAsksForPassword() {
        let script = StartupItem.adminRemovalScript(
            label: "x", path: "/Library/LaunchDaemons/it's.plist", trashPath: "/t/a.plist", domain: "system",
            owner: "501:20")
        #expect(script.hasSuffix("with administrator privileges"))
        #expect(script.contains("bootout system"))
        #expect(script.contains(#"'/Library/LaunchDaemons/it'\\''s.plist'"#))
    }

    @Test func loginItemScriptEscapesQuotes() {
        #expect(
            StartupItem.removeLoginItemScript(name: #"My "App""#)
                == #"tell application "System Events" to delete login item "My \"App\"""#)
    }
}
