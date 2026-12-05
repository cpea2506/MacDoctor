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
        text.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(
                of: "\"",
                with: "\\\""
            )
    }

    /// What an administrator-prompt command came to.
    public enum Outcome: Sendable, Equatable {
        case success
        /// The user dismissed the password prompt. Nothing was changed.
        case cancelled
        case failed(String)
    }

    /// osascript exits 0 on success and reports a dismissed password prompt as error -128. Anything
    /// else is a failure, with osascript's first line as the reason. This replaces searching the
    /// output for the word "error", which also matched harmless text.
    public static func outcome(status: Int32, output: String) -> Outcome {
        if status == 0 {
            return .success
        }
        if output.contains("(-128)") {
            return .cancelled
        }
        let reason =
            output.split(separator: "\n").first.map(String.init) ?? "macOS refused."
        return .failed(reason)
    }

    /// Runs `command` as root behind the macOS password prompt.
    public static func run(
        _ command: String,
        prompt: String,
        timeout: TimeInterval = 120
    ) async
        -> Outcome
    {
        let result = await CommandRunner.runChecked(
            "/usr/bin/osascript",
            ["-e", shell(command, prompt: prompt)],
            timeout: timeout
        )
        if result.timedOut {
            Log.admin.error("Administrator command timed out")
            return .failed("It took too long.")
        }
        let outcome = outcome(status: result.exitStatus, output: result.output)
        switch outcome {
        case .success:
            break
        case .cancelled:
            Log.admin.info("Password prompt dismissed")
        case .failed(let reason):
            Log.admin.error("Administrator command failed: \(reason, privacy: .public)")
        }
        return outcome
    }
}
