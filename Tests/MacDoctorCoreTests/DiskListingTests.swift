import Foundation
import MacDoctorCore
import Testing

struct DiskListingTests {
    @Test func listsFilesWithSizesAndFoldersAsStillMeasuring() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("listing-\(UUID().uuidString)")
        let fileManager = FileManager.default
        try fileManager.createDirectory(
            at: root.appendingPathComponent("Folder"),
            withIntermediateDirectories: true
        )
        try Data(count: 50_000).write(to: root.appendingPathComponent("data.bin"))
        try Data().write(to: root.appendingPathComponent(".hidden"))
        try fileManager.createSymbolicLink(
            atPath: root.appendingPathComponent("link").path,
            withDestinationPath: root.appendingPathComponent("Folder").path
        )
        defer { try? fileManager.removeItem(at: root) }

        let items = Dictionary(
            uniqueKeysWithValues: DiskListing.entries(in: root)
                .map {
                    (($0.path as NSString).lastPathComponent, $0)
                }
        )

        #expect(Set(items.keys) == ["Folder", "data.bin", ".hidden", "link"])
        #expect(items["Folder"]?.isMeasuring == true)
        #expect(items["data.bin"]?.isMeasuring == false)
        #expect((items["data.bin"]?.bytes ?? 0) >= 50_000)
        // A link to a folder is a small file, not a folder to walk into.
        #expect(items["link"]?.isMeasuring == false)
    }

    @Test func aMissingFolderListsNothing() {
        #expect(
            DiskListing.entries(
                in: URL(fileURLWithPath: "/nonexistent-\(UUID().uuidString)")
            )
            .isEmpty
        )
    }

    @Test func aMeasuringFolderSaysSo() {
        #expect(
            DiskItem(bytes: 0, path: "/x", isMeasuring: true).sizeText == "Measuring…"
        )
    }
}
