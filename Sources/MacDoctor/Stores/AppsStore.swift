import AppKit
import MacDoctorCore
import Observation

/// Installed apps, and uninstalling one: the app and, if the user agrees, the files it keeps.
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

    /// Another installed copy shares the bundle identifier, so both use the same settings and data.
    private func hasOtherCopy(of bundleID: String, besides app: AppInfo) -> Bool {
        NSWorkspace.shared.urlsForApplications(withBundleIdentifier: bundleID)
            .contains {
                $0.path != app.path && !$0.path.contains("/.Trash/")
            }
    }

    /// What uninstalling the app would remove: the app first, then the files it keeps in ~/Library.
    func plan(for app: AppInfo) async -> UninstallPlan {
        var items = [
            FootprintItem(path: app.path, kind: "App", isExact: true, bytes: app.bytes)
        ]
        var keptNote: String?
        if let bundleID = app.bundleID {
            if hasOtherCopy(of: bundleID, besides: app) {
                keptNote =
                    "Another copy of \(app.name) is installed, so its settings and data stay."
            }
            else {
                for var item in AppFootprint.find(bundleID: bundleID, appName: app.name) {
                    item.bytes = await FileSize.of(URL(fileURLWithPath: item.path))
                    items.append(item)
                }
            }
        }
        // A folder named exactly like the app is its own data, unless another installed app shares
        // the name; then it could be that app's, so it is offered but not checked.
        let nameIsShared = rows.contains { $0.name == app.name && $0.path != app.path }
        var homebrewNote: String?
        if app.source == .homebrew,
            let token = AppScanner.caskToken(
                forAppFile: URL(fileURLWithPath: app.path).lastPathComponent
            )
        {
            homebrewNote =
                "Installed with Homebrew. Run brew uninstall --cask \(token) afterwards so Homebrew forgets it."
        }
        return UninstallPlan(
            app: app,
            items: items,
            nameMatchesAreSafe: !nameIsShared,
            keptNote: keptNote,
            homebrewNote: homebrewNote
        )
    }

    /// Moves the chosen items to the Trash, which can be undone. Launch agents are stopped first
    /// so nothing restarts the app's helper while its files are being moved.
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
                "/bin/launchctl",
                ["bootout", "gui/\(getuid())", agent.path],
                timeout: 10
            )
        }
        let error = await Trash.recycle(chosen.map(\.path))
        let wording = RemovalWording(
            .trash,
            subject: RemovalWording.subject(name: app.name, count: 1)
        )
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
    /// The app first, then its files.
    let items: [FootprintItem]
    /// Whether files matched by the app's name can start checked.
    let nameMatchesAreSafe: Bool
    /// Why the app's files are not listed, when they are shared with another copy.
    let keptNote: String?
    let homebrewNote: String?
}
