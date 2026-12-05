import Foundation

/// The rules that keep the menu bar from offering to quit anything the user does not own
/// or that macOS needs to stay usable.
public enum ProcessGuard {
    private static let neverQuit: Set<String> = [
        "kernel_task", "launchd", "WindowServer", "loginwindow", "Finder", "Dock",
        "SystemUIServer", "MacDoctor",
    ]

    public static func canQuit(_ sample: ProcessSample, currentUID: UInt32, ownPID: Int32) -> Bool {
        sample.uid == currentUID && sample.id > 1 && sample.id != Int(ownPID)
            && !neverQuit.contains(sample.shortName)
    }
}
