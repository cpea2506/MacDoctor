import Foundation
import MacDoctorCore
import Testing

struct DownloadsAuditTests {
    private let now = Date(timeIntervalSince1970: 100 * 86_400)

    private func daysAgo(_ days: Int) -> Date {
        now.addingTimeInterval(-Double(days) * 86_400)
    }

    @Test func kindsComeFromTheExtension() {
        #expect(DownloadsAudit.kind(forName: "Slack-4.2.dmg") == .installers)
        #expect(DownloadsAudit.kind(forName: "tool.PKG") == .installers)
        #expect(DownloadsAudit.kind(forName: "photos.zip") == .archives)
        #expect(DownloadsAudit.kind(forName: "backup.tar.gz") == .archives)
        #expect(DownloadsAudit.kind(forName: "report.pdf") == .other)
        #expect(DownloadsAudit.kind(forName: "README") == .other)
    }

    @Test func unfinishedDownloadsAreSkipped() {
        for name in ["a.crdownload", "b.download", "c.part", "d.PARTIAL"] {
            #expect(DownloadsAudit.isInProgress(name), "\(name)")
        }
        #expect(!DownloadsAudit.isInProgress("a.zip"))
    }

    @Test func staleMeansEveryDateIsOld() {
        #expect(DownloadsAudit.isStale(dates: [daysAgo(120), daysAgo(200)], now: now))
        // Opened yesterday, though modified long ago.
        #expect(!DownloadsAudit.isStale(dates: [daysAgo(1), daysAgo(400)], now: now))
        // Added last week, though never opened.
        #expect(
            !DownloadsAudit.isStale(dates: [nil, daysAgo(400), daysAgo(7)], now: now)
        )
        #expect(DownloadsAudit.isStale(dates: [nil, daysAgo(91)], now: now))
        #expect(!DownloadsAudit.isStale(dates: [nil, daysAgo(89)], now: now))
        #expect(!DownloadsAudit.isStale(dates: [nil, nil], now: now))
    }

    @Test func findsMacOSInstallersOnly() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(
            "MacDoctorTests-\(UUID().uuidString)"
        )
        defer { try? FileManager.default.removeItem(at: folder) }
        for name in [
            "Install macOS Sequoia.app", "Install OS X El Capitan.app", "Safari.app",
            "Install Foo.app",
            "Install macOS Notes.txt",
        ] {
            try FileManager.default.createDirectory(
                at: folder.appendingPathComponent(name),
                withIntermediateDirectories: true
            )
        }
        let found = DownloadsAudit.macOSInstallers(in: folder).map(\.lastPathComponent)
        #expect(found == ["Install OS X El Capitan.app", "Install macOS Sequoia.app"])
        #expect(
            DownloadsAudit.macOSInstallers(in: folder.appendingPathComponent("nope"))
                .isEmpty
        )
    }
}
