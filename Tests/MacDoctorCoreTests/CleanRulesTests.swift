import Foundation
import MacDoctorCore
import Testing

struct CleanRulesTests {
    private func makeFolder(_ names: [String]) throws -> URL {
        // Resolved, because the system lists a temporary folder under its real /private path.
        let root = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
            .appendingPathComponent("caches-\(UUID().uuidString)")

        for name in names {
            try FileManager.default.createDirectory(
                at: root.appendingPathComponent(name), withIntermediateDirectories: true)
        }

        return root
    }

    @Test func offersOnlyCachesOfAppsThatAreNotRunning() throws {
        let root = try makeFolder([
            "com.apple.Safari", "com.example.player", "com.example.chat", "com.example.chat.ShipIt",
            "Browser", ".hidden", "Homebrew", "CloudKit", "GeoServices",
        ])
        defer { try? FileManager.default.removeItem(at: root) }
        let found = CleanRules.cacheFolders(
            in: root, skipping: [root.appendingPathComponent("Homebrew").path],
            runningNames: ["com.example.chat", "browser"])
        // Hidden, skipped and running apps keep their folders, and so do a running app's helpers.
        #expect(Set(found.map(\.lastPathComponent)) == ["com.example.player"])
    }

    @Test func onlyDirectChildrenOfSystemCachesAreDeletedAsRoot() {
        #expect(CleanRules.isSystemCacheFolder("/Library/Caches/com.example.App"))
        #expect(!CleanRules.isSystemCacheFolder("/Library/Caches"))
        #expect(!CleanRules.isSystemCacheFolder("/Library/Caches/"))
        #expect(!CleanRules.isSystemCacheFolder("/Library/Caches/a/b"))
        #expect(!CleanRules.isSystemCacheFolder("/Library/Caches/.."))
        #expect(!CleanRules.isSystemCacheFolder("/Library/Application Support/x"))
        #expect(!CleanRules.isSystemCacheFolder("/Library/Caches/../Preferences"))
    }

    @Test func buildsOneQuotedCommandOrNothing() {
        let command = CleanRules.systemRemovalCommand(paths: [
            "/Library/Caches/it's", "/Library/Caches/Two Words",
        ])
        #expect(command == #"/bin/rm -rf -- '/Library/Caches/it'\''s' '/Library/Caches/Two Words'"#)
        #expect(CleanRules.systemRemovalCommand(paths: []) == nil)
        #expect(
            CleanRules.systemRemovalCommand(paths: ["/Library/Caches/ok", "/etc/passwd"]) == nil)
    }

    @Test func offersMailAttachmentsAndDeviceUpdatesUnlessMailIsRunning() throws {
        let home = try makeFolder([
            "Library/Containers/com.apple.mail/Data/Library/Mail Downloads/ABC",
            "Library/iTunes/iPhone Software Updates",
        ])
        defer { try? FileManager.default.removeItem(at: home) }
        let update = home.appendingPathComponent(
            "Library/iTunes/iPhone Software Updates/Example.ipsw")
        FileManager.default.createFile(atPath: update.path, contents: Data())

        let all = CleanRules.refetchedFiles(home: home)
        #expect(Set(all.map(\.kind)) == ["Mail attachments", "Device updates"])

        let whileMailRuns = CleanRules.refetchedFiles(home: home, runningNames: ["com.apple.mail"])
        #expect(whileMailRuns.map(\.kind) == ["Device updates"])
        #expect(CleanRules.refetchedFiles(home: home.appendingPathComponent("nowhere")).isEmpty)
    }
}
