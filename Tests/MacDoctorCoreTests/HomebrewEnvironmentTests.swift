import Foundation
import MacDoctorCore
import Testing

struct HomebrewEnvironmentTests {
    private func makeHome(files: [String]) throws -> URL {
        let home = FileManager.default.temporaryDirectory
            .appendingPathComponent("brewenv-\(UUID().uuidString)")
        for file in files {
            let url = home.appendingPathComponent(file)
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try Data().write(to: url)
        }
        return home
    }

    @Test func putsHomebrewFirstOnThePathOnce() {
        let vars = HomebrewEnvironment.variables(
            base: ["PATH": "/usr/bin:/opt/homebrew/bin:/bin"],
            home: "/nonexistent"
        )
        #expect(
            vars["PATH"]
                == "/opt/homebrew/bin:/opt/homebrew/sbin:/usr/local/bin:/usr/local/sbin:/usr/bin:/bin"
        )
    }

    @Test func pointsAtTheConfigFolderWhereTheTrustListLives() throws {
        let home = try makeHome(files: [".config/homebrew/trust.json"])
        defer { try? FileManager.default.removeItem(at: home) }
        let vars = HomebrewEnvironment.variables(base: [:], home: home.path)
        #expect(vars["XDG_CONFIG_HOME"] == home.path + "/.config")
    }

    @Test func leavesTheConfigFolderAloneWhenItIsNotNeeded() throws {
        let home = try makeHome(files: [
            ".config/homebrew/trust.json", ".homebrew/trust.json",
        ])
        defer { try? FileManager.default.removeItem(at: home) }
        // Homebrew already finds its trust list in ~/.homebrew.
        #expect(
            HomebrewEnvironment.variables(base: [:], home: home.path)["XDG_CONFIG_HOME"]
                == nil
        )
        // A variable that is already set is never replaced.
        #expect(
            HomebrewEnvironment.variables(
                base: ["XDG_CONFIG_HOME": "/x"],
                home: home.path
            )[
                "XDG_CONFIG_HOME"
            ] == nil
        )
    }
}
