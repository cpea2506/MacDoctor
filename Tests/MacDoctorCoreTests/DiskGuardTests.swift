import Foundation
import MacDoctorCore
import Testing

struct DiskGuardTests {
    private let home = "/Users/me"

    @Test func offersThingsInsideHomeFolders() {
        #expect(DiskGuard.canTrash("/Users/me/Movies/big.mov", home: home))
        #expect(DiskGuard.canTrash("/Users/me/Library/Caches/com.x.app", home: home))
    }

    @Test func protectsLibrariesAndToolFolders() {
        #expect(!DiskGuard.canTrash("/Users/me/Pictures/Family.photoslibrary", home: home))
        #expect(!DiskGuard.canTrash("/Users/me/Pictures/Family.photoslibrary/x/y", home: home))
        #expect(!DiskGuard.canTrash("/Users/me/.local/share/tool", home: home))
        #expect(!DiskGuard.canTrash("/Users/me/.ssh/id_example", home: home))
        #expect(DiskGuard.canTrash("/Users/me/Projects/.cache/x", home: home))
    }

    @Test func protectsPlacesAndAnythingOutsideHome() {
        #expect(!DiskGuard.canTrash("/Users/me", home: home))
        #expect(!DiskGuard.canTrash("/Users/me/Documents", home: home))
        #expect(!DiskGuard.canTrash("/Users/me/Library", home: home))
        #expect(!DiskGuard.canTrash("/Users/me/Library/Caches", home: home))
        #expect(!DiskGuard.canTrash("/Users/other/Movies/big.mov", home: home))
        #expect(!DiskGuard.canTrash("/Users/me/../other/x/y", home: home))
        #expect(!DiskGuard.canTrash("/Applications/Safari.app", home: home))
    }

    @Test func doesNotFollowASymlinkedFolderOutOfHome() throws {
        let fileManager = FileManager.default
        let root = fileManager.temporaryDirectory.appendingPathComponent(
            "disk-\(UUID().uuidString)")
        let outside = root.appendingPathComponent("outside/data")
        let home = root.appendingPathComponent("home")
        try fileManager.createDirectory(at: outside, withIntermediateDirectories: true)
        try fileManager.createDirectory(
            at: home.appendingPathComponent("Library"), withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: root) }
        // ~/Library/Caches is redirected to a folder outside home.
        try fileManager.createSymbolicLink(
            atPath: home.appendingPathComponent("Library/Caches").path,
            withDestinationPath: root.appendingPathComponent("outside").path)
        let path = home.appendingPathComponent("Library/Caches/data/file").path
        #expect(!DiskGuard.canTrash(path, home: home.path))
    }
}
