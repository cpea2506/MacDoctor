import Foundation
import MacDoctorCore
import Testing

struct AppFootprintTests {
    /// A throwaway home folder with the given files and folders under Library.
    private func makeHome(_ paths: [String]) throws -> URL {
        let home = FileManager.default.temporaryDirectory
            .appendingPathComponent("footprint-\(UUID().uuidString)")
        for path in paths {
            let url = home.appendingPathComponent("Library/\(path)")
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try Data("x".utf8).write(to: url)
        }
        return home
    }

    @Test func findsFilesNamedAfterTheBundleIdentifier() throws {
        let home = try makeHome([
            "Preferences/org.example.App.plist",
            "Preferences/ByHost/org.example.App.ABC123.plist",
            "Caches/org.example.App/data",
            "Application Support/org.example.App/db",
            "Saved Application State/org.example.App.savedState/x",
            "LaunchAgents/org.example.App.helper.plist",
        ])
        defer { try? FileManager.default.removeItem(at: home) }
        let items = AppFootprint.find(
            bundleID: "org.example.App",
            appName: "Example",
            home: home.path
        )
        let kinds = Set(items.map(\.kind))
        #expect(items.count == 6)
        #expect(items.allSatisfy { $0.isExact })
        #expect(
            kinds.isSuperset(of: [
                "Settings", "Cache", "Data", "Saved state", "Launch agent",
            ])
        )
    }

    @Test func leavesOtherAppsAlone() throws {
        let home = try makeHome([
            "Preferences/org.example.App.plist",
            "Preferences/org.example.AppTwo.plist",
            "Caches/org.other.Thing/x",
        ])
        defer { try? FileManager.default.removeItem(at: home) }
        let items = AppFootprint.find(
            bundleID: "org.example.App",
            appName: "Example",
            home: home.path
        )
        // "org.example.AppTwo" only shares a prefix, so it is another app's file.
        #expect(
            items.map { ($0.path as NSString).lastPathComponent } == [
                "org.example.App.plist"
            ]
        )
    }

    @Test func findsDataNamedLikeTheAppAndMarksItAsAMatchByName() throws {
        let home = try makeHome(["Application Support/Example/db", "Logs/Example/log"])
        defer { try? FileManager.default.removeItem(at: home) }
        let items = AppFootprint.find(
            bundleID: "org.example.App",
            appName: "Example",
            home: home.path
        )
        #expect(items.count == 2)
        #expect(items.allSatisfy { !$0.isExact })
    }

    @Test func refusesAppleAndUnsafeIdentifiersAndNames() throws {
        let home = try makeHome([
            "Preferences/com.apple.Safari.plist", "Application Support/ab/x",
        ])
        defer { try? FileManager.default.removeItem(at: home) }
        #expect(
            AppFootprint.find(
                bundleID: "com.apple.Safari",
                appName: "Safari",
                home: home.path
            )
            .isEmpty
        )
        #expect(
            AppFootprint.find(bundleID: "../evil", appName: "x", home: home.path).isEmpty
        )
        // A two-letter name could match too much, so it is not searched by name.
        #expect(
            AppFootprint.find(bundleID: "org.example.App", appName: "ab", home: home.path)
                .isEmpty
        )
        #expect(
            AppFootprint.find(
                bundleID: "org.example.App",
                appName: "../x",
                home: home.path
            )
            .isEmpty
        )
    }
}
