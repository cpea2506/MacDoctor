import Foundation

/// One plain-language line for system processes people often mistake for a problem.
public enum ProcessNotes {
    private static let notes: [(prefix: String, note: String)] = [
        (
            "kernel_task",
            "macOS uses this to cool the CPU. High use means the Mac is hot."
        ),
        ("mds", "Spotlight is indexing. It settles on its own, often within an hour."),
        (
            "mdworker",
            "Spotlight is indexing. It settles on its own, often within an hour."
        ),
        ("backupd", "Time Machine is backing up."),
        (
            "WindowServer",
            "Draws everything on screen. Busy with many windows or displays."
        ),
        ("photoanalysisd", "Photos is analysing your library. It pauses while you work."),
        ("mediaanalysisd", "Photos is analysing your library. It pauses while you work."),
        ("softwareupdated", "Checking for or downloading macOS updates."),
        ("cloudd", "iCloud is syncing files."),
        ("bird", "iCloud Drive is syncing files."),
        ("trustd", "Verifying app and certificate signatures."),
        ("fseventsd", "Tracking file changes for Spotlight and Time Machine."),
    ]

    public static func note(for processName: String) -> String? {
        let name = (processName as NSString).lastPathComponent
        return notes.first { name == $0.prefix || name.hasPrefix($0.prefix + "_") }?.note
    }
}
