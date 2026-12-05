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
                at: root.appendingPathComponent(name),
                withIntermediateDirectories: true
            )
        }
        return root
    }

    @Test func offersOnlyCachesOfAppsThatAreNotRunning() throws {
        let root = try makeFolder([
            "com.apple.Safari", "com.example.player", "com.example.chat",
            "com.example.chat.ShipIt",
            "Browser", ".hidden", "Homebrew", "CloudKit", "GeoServices",
        ])
        defer { try? FileManager.default.removeItem(at: root) }
        let found = CleanRules.cacheFolders(
            in: root,
            skipping: [root.appendingPathComponent("Homebrew").path],
            runningNames: ["com.example.chat", "browser"]
        )
        // Apple's, hidden, skipped and running apps' folders are left out. "com.example.chat.ShipIt"
        // belongs to the running Slack too.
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
        #expect(
            command
                == #"/bin/rm -rf -- '/Library/Caches/it'\''s' '/Library/Caches/Two Words'"#
        )
        #expect(CleanRules.systemRemovalCommand(paths: []) == nil)
        #expect(
            CleanRules.systemRemovalCommand(paths: ["/Library/Caches/ok", "/etc/passwd"])
                == nil
        )
    }
}
