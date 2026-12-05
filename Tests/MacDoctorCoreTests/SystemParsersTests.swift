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
              PID   UID  %CPU    RSS COMM
              501   501  72.5  204800 /Applications/Web App.app/Contents/MacOS/Web App
              502     0   1.0    8192 /usr/libexec/foo
            """
        let samples = SystemParsers.processes(from: text)
        #expect(samples.count == 2)
        #expect(samples[0].id == 501)
        #expect(samples[0].uid == 501)
        #expect(samples[1].uid == 0)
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
        #expect(
            items.map(\.path) == ["/Users/x/Library/Caches/com.example", "/Users/x/Library/Caches"])
    }

    @Test func memoryPressureReadsTheKernelLevel() {
        #expect(SystemParsers.memoryPressure(from: "1\n") == .normal)
        #expect(SystemParsers.memoryPressure(from: "2") == .warning)
        #expect(SystemParsers.memoryPressure(from: "4") == .critical)
        #expect(SystemParsers.memoryPressure(from: "garbage") == .normal)
    }

    @Test func verdictFollowsPressureNotFreeRAM() {
        var snapshot = HealthSnapshot()
        snapshot.freeMB = 50
        snapshot.compressorMB = 5_000
        #expect(snapshot.verdict == .ok)
        snapshot.pressure = .warning
        #expect(snapshot.verdict == .warn)
        snapshot.pressure = .critical
        #expect(snapshot.verdict == .critical)
        snapshot.pressure = .normal
        snapshot.pageInsPerSec = 500
        #expect(snapshot.verdict == .critical)
    }

    @Test func verdictTextNamesOnlyAnAppYouCanClose() {
        var snapshot = HealthSnapshot()
        snapshot.pressure = .warning
        snapshot.suggestion = "Safari"
        #expect(snapshot.verdictText.contains("Closing Safari would help most."))
        snapshot.suggestion = nil
        #expect(!snapshot.verdictText.contains("Closing"))
    }

    @Test func childrenDropTheFolderItself() {
        let text =
            "100\t/Users/me/Library/Caches/a\n40\t/Users/me/Library/Caches/b\n150\t/Users/me/Library/Caches\n"
        let items = SystemParsers.children(of: "/Users/me/Library/Caches", from: text)
        #expect(items.map(\.path) == ["/Users/me/Library/Caches/a", "/Users/me/Library/Caches/b"])
        #expect(SystemParsers.children(of: "/Users/me/Library/Caches/", from: text).count == 2)
    }
}

struct StorageInfoTests {
    @Test func levelFollowsFreeSpace() {
        func level(freePercent: Int64) -> StorageInfo.Level {
            StorageInfo(totalBytes: 100, freeBytes: freePercent).level
        }
        #expect(level(freePercent: 40) == .healthy)
        #expect(level(freePercent: 10) == .healthy)
        #expect(level(freePercent: 9) == .filling)
        #expect(level(freePercent: 4) == .critical)
    }

    @Test func fractionsAddUp() {
        let info = StorageInfo(totalBytes: 500, freeBytes: 125)
        #expect(info.usedBytes == 375)
        #expect(info.usedFraction == 0.75)
        #expect(info.freeFraction == 0.25)
        #expect(StorageInfo(totalBytes: 0, freeBytes: 0).usedFraction == 0)
        #expect(StorageInfo(totalBytes: 100, freeBytes: 40, purgeableBytes: 10).freeBytes == 40)
    }
}

struct HiddenTopLevelItemsTests {
    @Test func picksOnlyDotFoldersDirectlyUnderTheRoot() {
        let text = """
            2048\t/Users/example/.cache
            1024\t/Users/example/.cache/tool
            4096\t/Users/example/Movies
            512\t/Users/example/Projects/.git
            9000\t/Users/example
            """
        let items = SystemParsers.hiddenTopLevelItems(from: text, root: "/Users/example")
        #expect(items.map(\.path) == ["/Users/example/.cache"])
    }
}
