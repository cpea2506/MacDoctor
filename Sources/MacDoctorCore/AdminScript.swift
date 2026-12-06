import Foundation

/// A wrapper that runs one shell command behind the macOS administrator password prompt.
/// The system dialog is the confirmation, so callers never handle the password.
public enum AdminScript {
    public static func quote(_ text: String) -> String {
        "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    public static func shell(_ command: String, prompt: String) -> String {
        "do shell script \"\(escaped(command))\" with prompt \"\(escaped(prompt))\" "
            + "with administrator privileges"
    }

    public static func escaped(_ text: String) -> String {
        text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(
            of: "\"", with: "\\\"")
    }

    /// The result of a command run behind the administrator prompt.
    public enum Outcome: Sendable, Equatable {
        case success
        /// The dismissal of the password prompt, after which nothing was changed.
        case cancelled
        case failed(String)
    }

    /// Treats error -128 as a cancel because `osascript` reports a dismissed password prompt that
    /// way, and anything else as a failure that shows the first line of its output.
    public static func outcome(status: Int32, output: String) -> Outcome {
        if status == 0 {
            return .success
        }

        if output.contains("(-128)") {
            return .cancelled
        }

        let reason = output.split(separator: "\n").first.map(String.init) ?? "macOS refused."

        return .failed(reason)
    }

    /// Runs a command as the user and reports it as `run` does, so callers share one result type.
    public static func runAsUser(_ command: String, timeout: TimeInterval = 120) async -> Outcome {
        let result = await CommandRunner.runChecked("/bin/sh", ["-c", command], timeout: timeout)

        return result.timedOut
            ? .failed("It took too long.")
            : outcome(status: result.exitStatus, output: result.output)
    }

    public static func run(_ command: String, prompt: String, timeout: TimeInterval = 120) async
        -> Outcome
    {
        let result = await CommandRunner.runChecked(
            "/usr/bin/osascript", ["-e", shell(command, prompt: prompt)], timeout: timeout)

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
