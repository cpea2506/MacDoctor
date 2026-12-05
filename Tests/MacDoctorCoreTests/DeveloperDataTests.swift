import Foundation
import MacDoctorCore
import Testing

struct DeveloperDataTests {
    private func makeRoot() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(
            "MacDoctorTests-\(UUID().uuidString)"
        )
        let fm = FileManager.default
        for path in [
            "iOS DeviceSupport/16.4 (20E247)", "iOS DeviceSupport/17.0 (21A329)",
            "watchOS DeviceSupport/9.0", "Archives/2024-01-01/App.xcarchive",
        ] {
            try fm.createDirectory(
                at: root.appendingPathComponent(path),
                withIntermediateDirectories: true
            )
        }
        try Data().write(to: root.appendingPathComponent("iOS DeviceSupport/.hidden"))
        return root
    }

    @Test func findsDeviceSupportAndArchivesAndSkipsHiddenFiles() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let items = DeveloperData.xcodeItems(xcodeRoot: root)
        #expect(items.count == 4)
        #expect(items.filter { $0.kind == .deviceSupport }.count == 3)
        #expect(items.filter { $0.kind == .archives }.count == 1)
    }

    @Test func aMissingFolderGivesNothing() {
        let nowhere = URL(fileURLWithPath: "/nonexistent-\(UUID().uuidString)")
        #expect(DeveloperData.xcodeItems(xcodeRoot: nowhere).isEmpty)
    }

    @Test func countsUnavailableSimulators() {
        let output = """
            == Devices ==
            -- iOS 27.3 --
                iPhone 17 (AAAA) (Shutdown)
            -- Unavailable: com.apple.CoreSimulator.SimRuntime.iOS-16-0 --
                iPhone 14 (BBBB) (Shutdown) (unavailable, runtime profile not found)
                iPad Pro (CCCC) (Shutdown) (unavailable, runtime profile not found)
            """
        #expect(DeveloperData.unavailableSimulatorCount(fromSimctl: output) == 2)
        #expect(
            DeveloperData.unavailableSimulatorCount(fromSimctl: "== Devices ==\n") == 0
        )
    }

    @Test func backupDetailReadsTheDeviceName() {
        let date = Date(timeIntervalSince1970: 5)
        let detail = DeveloperData.backupDetail(infoPlist: [
            "Device Name": "Joe's iPhone", "Last Backup Date": date,
        ])
        #expect(detail.name == "Joe's iPhone")
        #expect(detail.date == date)
        #expect(DeveloperData.backupDetail(infoPlist: [:]).name == "Unknown device")
    }

    @Test func deviceSupportArchivesAndBuildFoldersGoToTheTrash() {
        func item(_ kind: DeveloperDataKind) -> DeveloperItem {
            DeveloperItem(path: "/x", kind: kind, bytes: 1, modified: nil, detail: nil)
        }
        #expect(item(.deviceSupport).movesToTrash)
        #expect(item(.archives).movesToTrash)
        #expect(item(.buildFolders).movesToTrash)
        #expect(!item(.simulators).movesToTrash)
        #expect(!item(.backups).movesToTrash)
    }

    @Test func findsOnlyThePackageCachesThatExist() throws {
        let home = FileManager.default.temporaryDirectory
            .appendingPathComponent("caches-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: home) }
        for path in [".npm/_cacache", "Library/Caches/pip", ".cargo/registry/src"] {
            try FileManager.default.createDirectory(
                at: home.appendingPathComponent(path),
                withIntermediateDirectories: true
            )
        }
        let found = DeveloperData.packageCacheFolders(home: home)
        // ".cargo/registry/src" holds unpacked sources, not the download cache.
        #expect(Set(found.map(\.tool)) == ["npm", "pip"])
    }
}
