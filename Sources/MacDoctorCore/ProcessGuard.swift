import Foundation

/// Decides which processes the menu bar may offer to quit. Anything the user does not own, and
/// anything macOS needs to stay usable, is never offered.
public enum ProcessGuard {
    private static let neverQuit: Set<String> = [
        "kernel_task", "launchd", "WindowServer", "loginwindow", "Finder", "Dock",
        "SystemUIServer", "MacDoctor",
    ]

    public static func canQuit(
        _ sample: ProcessSample,
        currentUID: UInt32,
        ownPID: Int32
    ) -> Bool {
        sample.uid == currentUID && sample.id > 1 && sample.id != Int(ownPID)
            && !neverQuit.contains(sample.shortName)
    }
}
