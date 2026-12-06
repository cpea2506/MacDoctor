import Foundation

/// A rebuild MacDoctor can run, written with when it helps so nobody runs it for nothing.
public struct MaintenanceTask: Identifiable, Sendable {
    public let id: String
    public let title: String
    public let icon: String
    public let helpsWhen: String
    public let expect: String
    public let button: String
    public let done: String
    public let command: String
    public let prompt: String
    public let needsAdmin: Bool
}

/// The rebuilds that still do something on current macOS.
public enum Maintenance {
    public static let tasks: [MaintenanceTask] = [
        MaintenanceTask(
            id: "spotlight", title: "Rebuild the Spotlight index", icon: "magnifyingglass",
            helpsWhen:
                "Use it when search misses files that exist, or Spotlight stays busy for hours.",
            expect:
                "The index is erased and rebuilt in the background, so the Mac runs warmer for a while.",
            button: "Rebuild…", done: "The Spotlight index is rebuilding.",
            command: "/usr/bin/mdutil -E /",
            prompt: "MacDoctor wants to rebuild the Spotlight index.",
            needsAdmin: true),
        MaintenanceTask(
            id: "thumbnails", title: "Reset Quick Look thumbnails", icon: "photo",
            helpsWhen: "Use it when previews or file icons in Finder are blank or out of date.",
            expect: "Thumbnails are drawn again as you browse, which is slow at first.",
            button: "Reset…", done: "Thumbnails were reset.",
            command: "/usr/bin/qlmanage -r cache", prompt: "", needsAdmin: false),
        MaintenanceTask(
            id: "fonts", title: "Rebuild the font cache", icon: "textformat",
            helpsWhen: "Use it when fonts look wrong, or an installed font is missing in apps.",
            expect: "Restart the Mac afterwards so macOS builds the cache again.",
            button: "Rebuild…", done: "The font cache was removed. Restart to rebuild it.",
            command: "/usr/bin/atsutil databases -removeUser", prompt: "", needsAdmin: false),
    ]
}
