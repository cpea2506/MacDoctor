import Foundation
import MacDoctorCore
import Testing

struct DeletionGuardTests {
    private let home = "/Users/me"

    @Test func refusesMalformedPaths() {
        #expect(DeletionGuard.rejection(for: "", home: home) != nil)
        #expect(DeletionGuard.rejection(for: "relative/path", home: home) != nil)
        #expect(DeletionGuard.rejection(for: "/Users/me/a/../../you", home: home) != nil)
        #expect(DeletionGuard.rejection(for: "/Users/me/bad\nname", home: home) != nil)
    }

    @Test func refusesThePlacesEverythingIsBuiltOn() {
        for path in [
            "/", "/System/Library", "/usr/bin/ls", "/Applications", "/Users", "/Users/me",
        ] {
            #expect(DeletionGuard.rejection(for: path, home: home) != nil, "\(path)")
        }
        for folder in ["Library", "Documents", "Desktop", "Downloads"] {
            #expect(
                DeletionGuard.rejection(for: "/Users/me/\(folder)", home: home) != nil
            )
        }
    }

    @Test func allowsThingsInsideThem() {
        #expect(
            DeletionGuard.rejection(for: "/Applications/Slack.app", home: home) == nil
        )
        #expect(
            DeletionGuard.rejection(for: "/Users/me/Downloads/old.dmg", home: home) == nil
        )
        #expect(
            DeletionGuard.rejection(for: "/Users/me/Library/Caches/x", home: home) == nil
        )
    }

    @Test func seesThroughASymlinkedFolderInThePath() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("guard-\(UUID().uuidString)")
        try FileManager.default.createDirectory(
            at: root,
            withIntermediateDirectories: true
        )
        defer { try? FileManager.default.removeItem(at: root) }
        // "innocent" looks like a normal folder but leads into /System.
        let link = root.appendingPathComponent("innocent")
        try FileManager.default.createSymbolicLink(
            atPath: link.path,
            withDestinationPath: "/System/Library"
        )
        let path = link.appendingPathComponent("CoreServices").path
        #expect(DeletionGuard.rejection(for: path, home: root.path) != nil)
    }

    @Test func movingASymlinkItselfIsAllowed() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("guard-\(UUID().uuidString)")
        try FileManager.default.createDirectory(
            at: root,
            withIntermediateDirectories: true
        )
        defer { try? FileManager.default.removeItem(at: root) }
        let link = root.appendingPathComponent("shortcut")
        try FileManager.default.createSymbolicLink(
            atPath: link.path,
            withDestinationPath: "/System/Library"
        )
        // The link goes to the Trash; its target is not touched.
        #expect(DeletionGuard.rejection(for: link.path, home: root.path) == nil)
    }
}
