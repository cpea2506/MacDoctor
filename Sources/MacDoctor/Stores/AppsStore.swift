import AppKit
import MacDoctorCore
import Observation

/// Installed apps and their uninstall, which offers the app and, if the user agrees, its files.
@Observable
@MainActor
final class AppsStore {
    var rows: [AppInfo] = []
    var scannedAt: Date?
    var isScanning = false
    var message: String?

    func scan() async {
        guard !isScanning else {
            return
        }

        isScanning = true
        defer { isScanning = false }
        rows = await AppScanner.scan()
        scannedAt = Date()
    }

    func canRemove(_ app: AppInfo) -> Bool {
        app.source != .builtIn
    }

    private func isRunning(_ app: AppInfo) -> Bool {
        NSWorkspace.shared.runningApplications.contains { $0.bundleURL?.path == app.path }
    }

    /// Detects a second copy with the same bundle identifier, which shares settings and data.
    private func hasOtherCopy(of bundleID: String, besides app: AppInfo) -> Bool {
        NSWorkspace.shared.urlsForApplications(withBundleIdentifier: bundleID).contains {
            $0.path != app.path && !$0.path.contains("/.Trash/")
        }
    }

    /// Builds the plan before anything is touched so the user can review it first.
    func plan(for app: AppInfo) async -> UninstallPlan {
        var items = [FootprintItem(path: app.path, kind: "App", isExact: true, bytes: app.bytes)]
        var keptNote: String?

        if let bundleID = app.bundleID {
            if hasOtherCopy(of: bundleID, besides: app) {
                keptNote =
                    "Another copy of \(app.name) is installed, so its settings and data stay."
            } else {
                for var item in AppFootprint.find(bundleID: bundleID, appName: app.name) {
                    item.bytes = await FileSize.of(URL(fileURLWithPath: item.path))
                    items.append(item)
                }
            }
        }

        // A folder named exactly like the app is its own data, unless another installed app shares
        // the name. Then it could be that app's, so it is offered but not checked.
        let nameIsShared = rows.contains { $0.name == app.name && $0.path != app.path }
        var homebrewNote: String?

        if app.source == .homebrew,
            let token = AppScanner.caskToken(
                forAppFile: URL(fileURLWithPath: app.path).lastPathComponent)
        {
            homebrewNote =
                "Installed with Homebrew. Run brew uninstall --cask \(token) afterwards so Homebrew forgets it."
        }

        let xcodeNote =
            app.bundleID?.hasPrefix("com.apple.dt.Xcode") == true
            ? "Build data is shared by all Xcode versions. Quit Xcode, then find it in Clean." : nil

        return UninstallPlan(
            app: app, items: items, nameMatchesAreSafe: !nameIsShared, keptNote: keptNote,
            homebrewNote: homebrewNote, xcodeNote: xcodeNote)
    }

    /// Stops launch agents before moving files so nothing restarts the app's helper mid-move.
    func uninstall(_ plan: UninstallPlan, paths: Set<String>) async {
        let app = plan.app
        guard canRemove(app) else {
            return
        }
        guard !isRunning(app) else {
            message = "Quit \(app.name) first, then try again."

            return
        }

        let chosen = plan.items.filter { paths.contains($0.path) || $0.path == app.path }

        for agent in chosen where agent.kind == "Launch agent" {
            _ = await CommandRunner.runChecked(
                "/bin/launchctl", ["bootout", "gui/\(getuid())", agent.path], timeout: 10)
        }

        let error = await Trash.recycle(chosen.map(\.path))
        let wording = RemovalWording(
            .trash, subject: RemovalWording.subject(name: app.name, count: 1))

        if let error {
            message = wording.failure(error)
        }

        // A move can succeed for some items and fail for others, so look at the app itself.
        if !FileManager.default.fileExists(atPath: app.path) {
            rows.removeAll { $0.id == app.id }
            if error == nil {
                let extra = chosen.count - 1
                message =
                    extra > 0
                    ? "\(wording.done) \(counted(extra, "related item")) went with it."
                    : wording.done
            }
        }
    }
}

/// Everything an uninstall offers to move to the Trash, for the user to review first.
struct UninstallPlan: Identifiable {
    let app: AppInfo
    var id: String { app.id }
    let items: [FootprintItem]
    let nameMatchesAreSafe: Bool
    let keptNote: String?
    let homebrewNote: String?
    let xcodeNote: String?
}
