import Foundation
import MacDoctorCore
import Testing

struct ProjectArtifactsTests {
    private let now = Date(timeIntervalSince1970: 1_000 * 86_400)
    private var old: Date { now.addingTimeInterval(-120 * 86_400) }
    private var fresh: Date { now.addingTimeInterval(-5 * 86_400) }

    private func make(_ root: URL, _ paths: [String], date: Date) throws {
        let fm = FileManager.default
        for path in paths {
            let url = root.appendingPathComponent(path)
            if path.hasSuffix("/") {
                try fm.createDirectory(at: url, withIntermediateDirectories: true)
            }
            else {
                try fm.createDirectory(
                    at: url.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                try Data().write(to: url)
                try fm.setAttributes([.modificationDate: date], ofItemAtPath: url.path)
            }
        }
    }

    private func root() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(
            "MacDoctorTests-\(UUID().uuidString)"
        )
    }

    @Test func findsFoldersOfAbandonedProjectsOnly() throws {
        let root = root()
        defer { try? FileManager.default.removeItem(at: root) }
        try make(root, ["old-web/package.json", "old-web/node_modules/"], date: old)
        try make(root, ["old-rust/Cargo.toml", "old-rust/target/"], date: old)
        try make(root, ["live-web/package.json", "live-web/node_modules/"], date: fresh)
        let found = ProjectArtifacts.find(in: root, now: now)
        let names = Set(
            found.map { "\($0.project.lastPathComponent)/\($0.url.lastPathComponent)" }
        )
        #expect(names == ["old-web/node_modules", "old-rust/target"])
    }

    @Test func aFolderWithoutItsManifestIsLeftAlone() throws {
        let root = root()
        defer { try? FileManager.default.removeItem(at: root) }
        // "target" and "build" next to nothing that proves a project: not ours to judge.
        try make(root, ["docs/target/"], date: old)
        #expect(ProjectArtifacts.find(in: root, now: now).isEmpty)
    }

    @Test func recentGitActivityKeepsAProjectAlive() throws {
        let root = root()
        defer { try? FileManager.default.removeItem(at: root) }
        try make(root, ["app/package.json", "app/node_modules/"], date: old)
        try make(root, ["app/.git/index"], date: fresh)
        #expect(ProjectArtifacts.find(in: root, now: now).isEmpty)
    }

    @Test func findsOldPythonEnvironmentsByTheirMarkerFile() throws {
        let root = root()
        defer { try? FileManager.default.removeItem(at: root) }
        try make(root, ["tool/.venv/pyvenv.cfg"], date: old)
        try make(root, ["tool2/env/pyvenv.cfg"], date: fresh)
        let found = ProjectArtifacts.find(in: root, now: now)
        #expect(found.map(\.url.lastPathComponent) == [".venv"])
        #expect(found.first?.label == "Python environment")
    }

    @Test func doesNotLookInsideAMatchedFolder() throws {
        let root = root()
        defer { try? FileManager.default.removeItem(at: root) }
        try make(
            root,
            [
                "p/package.json", "p/node_modules/dep/package.json",
                "p/node_modules/dep/node_modules/",
            ],
            date: old
        )
        #expect(ProjectArtifacts.find(in: root, now: now).count == 1)
    }

    @Test func recognisesMoreRebuildableFolders() throws {
        let root = root()
        defer { try? FileManager.default.removeItem(at: root) }
        try make(root, ["site/package.json", "site/.next/", "site/.turbo/"], date: old)
        try make(root, ["app/build.gradle.kts", "app/.gradle/"], date: old)
        try make(root, ["flutter/pubspec.yaml", "flutter/.dart_tool/"], date: old)
        let found = ProjectArtifacts.find(in: root, now: now)
        let names = Set(
            found.map { "\($0.project.lastPathComponent)/\($0.url.lastPathComponent)" }
        )
        #expect(
            names == ["site/.next", "site/.turbo", "app/.gradle", "flutter/.dart_tool"]
        )
    }

    @Test func foldersNamedBuildOrDistAreNotGuessedAt() throws {
        let root = root()
        defer { try? FileManager.default.removeItem(at: root) }
        // These are often source code, so no manifest makes them a safe bet.
        try make(
            root,
            ["lib/package.json", "lib/dist/", "lib/build/", "lib/vendor/"],
            date: old
        )
        #expect(ProjectArtifacts.find(in: root, now: now).isEmpty)
    }

    @Test func aProjectWithARunningProcessIsInUse() {
        let folder = BuildFolder(
            url: URL(fileURLWithPath: "/Users/me/code/app/node_modules"),
            project: URL(fileURLWithPath: "/Users/me/code/app"),
            label: "x",
            lastActivity: old
        )
        let lsof = "p123\nn/Users/me/code/app/server\np456\nn/Users/me\nnot-a-path\n"
        let dirs = ProjectArtifacts.workingDirectories(fromLsof: lsof)
        #expect(dirs == ["/Users/me/code/app/server", "/Users/me"])
        #expect(ProjectArtifacts.isInUse(folder, workingDirectories: dirs))
        // A sibling whose name only starts the same way is a different project.
        #expect(
            !ProjectArtifacts.isInUse(folder, workingDirectories: ["/Users/me/code/app2"])
        )
        #expect(!ProjectArtifacts.isInUse(folder, workingDirectories: ["/Users/me"]))
    }
}
