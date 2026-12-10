import Foundation
import MacDoctorCore
import Observation

/// The size of the Trash and the way to empty it.
@Observable
@MainActor
final class TrashStore {
    var bytes: Int64 = 0
    /// Whether macOS refused to list the Trash, which means Full Disk Access is missing.
    var isDenied = false
    var isWorking = false
    var scannedAt: Date?
    var message: String?

    private let trash = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".Trash")

    func scan() async {
        guard !isWorking else {
            return
        }

        isWorking = true
        defer { isWorking = false }

        do {
            let items = try FileManager.default.contentsOfDirectory(
                at: trash, includingPropertiesForKeys: nil)
            bytes = await FileSize.sizes(of: items).reduce(0) { $0 + ($1 ?? 0) }
            isDenied = false
        } catch {
            bytes = 0
            isDenied = FileManager.default.fileExists(atPath: trash.path)
        }

        scannedAt = Date()
    }

    /// Asks Finder to empty the Trash so locked items and the Put Back data are handled by macOS.
    func empty() async {
        guard !isWorking else {
            return
        }

        isWorking = true
        message = nil

        let result = await CommandRunner.runChecked(
            "/usr/bin/osascript", ["-e", "tell application \"Finder\" to empty the trash"],
            timeout: 600)
        isWorking = false

        if result.exitStatus != 0 {
            message =
                result.timedOut
                ? "It took too long."
                : result.output.contains("-1743")
                    ? "Allow MacDoctor to control Finder in System Settings > Privacy & Security > Automation."
                    : "Finder could not empty the Trash."
        }

        await scan()
    }
}
