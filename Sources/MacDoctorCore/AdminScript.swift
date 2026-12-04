import Foundation

/// Builds AppleScript that runs one shell command behind the macOS administrator password prompt.
/// The system dialog is the confirmation, so callers never handle the password.
public enum AdminScript {
    /// Single-quotes `text` for /bin/sh.
    public static func quote(_ text: String) -> String {
        "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    public static func shell(_ command: String, prompt: String) -> String {
        "do shell script \"\(escaped(command))\" with prompt \"\(escaped(prompt))\" "
            + "with administrator privileges"
    }

    /// Escapes text for use inside an AppleScript string literal.
    public static func escaped(_ text: String) -> String {
        text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(
            of: "\"", with: "\\\"")
    }
}
