import Foundation

public struct CommandResult: Sendable {
    public let output: String
    /// True when the command ran past its time limit and was stopped.
    public let timedOut: Bool
    /// The process exit status, or -1 when the command could not be started at all.
    public let exitStatus: Int32

    public init(output: String, timedOut: Bool, exitStatus: Int32) {
        self.output = output
        self.timedOut = timedOut
        self.exitStatus = exitStatus
    }
}

/// Runs command-line tools off the main thread and returns combined output.
public enum CommandRunner {
    /// Carries one running process and its timeout flag between the timer and the reader.
    private final class RunState: @unchecked Sendable {
        let process: Process
        private let lock = NSLock()
        private var stopped = false

        init(_ process: Process) {
            self.process = process
        }

        var timedOut: Bool {
            lock.withLock { stopped }
        }

        func stop() {
            guard process.isRunning else {
                return
            }
            lock.withLock { stopped = true }
            process.terminate()
            // A stubborn process gets two seconds, then is killed.
            DispatchQueue.global()
                .asyncAfter(deadline: .now() + 2) { [process] in
                    if process.isRunning {
                        kill(process.processIdentifier, SIGKILL)
                    }
                }
        }
    }

    public static func run(
        _ path: String,
        _ arguments: [String],
        timeout: TimeInterval = 60,
        environment: [String: String] = [:]
    ) async -> String {
        await runChecked(path, arguments, timeout: timeout, environment: environment)
            .output
    }

    /// Like `run`, but says whether the limit was hit, so a caller never mistakes the partial
    /// output of a stopped command for a real answer.
    /// `environment` is added to the variables the app already has, replacing any with the same name.
    public static func runChecked(
        _ path: String,
        _ arguments: [String],
        timeout: TimeInterval = 60,
        environment: [String: String] = [:]
    ) async -> CommandResult {
        await Task.detached(priority: .utility) {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: path)
            process.arguments = arguments
            if !environment.isEmpty {
                process.environment = ProcessInfo.processInfo.environment.merging(
                    environment
                ) {
                    $1
                }
            }

            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = pipe

            do {
                try process.run()
            }
            catch {
                Log.commands.error(
                    "Could not start \(path, privacy: .public): \(error.localizedDescription, privacy: .public)"
                )
                return CommandResult(output: "", timedOut: false, exitStatus: -1)
            }

            let state = RunState(process)
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout) { state.stop() }

            // Read before waiting so a full pipe buffer cannot deadlock.
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            if state.timedOut {
                Log.commands.notice(
                    "Stopped \(path, privacy: .public) after \(Int(timeout)) seconds"
                )
            }
            return CommandResult(
                output: String(data: data, encoding: .utf8) ?? "",
                timedOut: state.timedOut,
                exitStatus: process.terminationStatus
            )
        }
        .value
    }
}
