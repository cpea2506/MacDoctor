import AppKit
import MacDoctorCore
import Observation

/// Installed apps, and removing one: to the Trash by default, or through Mole when it is installed.
@Observable
@MainActor
final class AppsStore {
    var rows: [AppInfo] = []
    var scannedAt: Date?
    var isScanning = false
    /// Result of the last removal, shown in the Apps bar.
    var message: String?

    func scan() async {
        isScanning = true
        defer { isScanning = false }
        rows = await AppScanner.scan()
        scannedAt = Date()
    }

    var moleInstalled: Bool {
        AppRemoval.locateMole() != nil
    }

    func canRemove(_ app: AppInfo) -> Bool {
        app.source != .builtIn
    }

    private func isRunning(_ app: AppInfo) -> Bool {
        NSWorkspace.shared.runningApplications.contains { $0.bundleURL?.path == app.path }
    }

    /// Moves the app bundle to the Trash, which can be undone. Settings and caches stay behind.
    func moveToTrash(_ app: AppInfo) async {
        guard canRemove(app) else {
            return
        }
        guard !isRunning(app) else {
            message = "Quit \(app.name) first, then try again."
            return
        }
        let error = await Trash.recycle([app.path])
        let wording = RemovalWording(
            .trash, subject: RemovalWording.subject(name: app.name, count: 1))
        if let error {
            message = wording.failure(error)
        } else {
            rows.removeAll { $0.id == app.id }
            message = wording.done
        }
    }

    /// Opens Terminal on `mo uninstall`. Mole asks for its own confirmation and also removes
    /// the app's leftover files, so it is shown to the person instead of run silently.
    func uninstallWithMole(_ app: AppInfo) async {
        guard canRemove(app), let mole = AppRemoval.locateMole() else {
            return
        }
        let list = await CommandRunner.run(mole, ["uninstall", "--list"], timeout: 30)
        let name =
            AppRemoval.moleName(forAppAt: app.path, fromList: list)
            ?? URL(fileURLWithPath: app.path).deletingPathExtension().lastPathComponent
        let script = AppRemoval.terminalScript(running: AppRemoval.moleCommand(uninstallName: name))
        let result = await CommandRunner.runChecked("/usr/bin/osascript", ["-e", script])
        message =
            result.exitStatus != 0
            ? "Could not open Terminal. Allow MacDoctor to control Terminal in System Settings."
            : "Mole is open in Terminal. Confirm there to finish."
    }
}
