import Foundation

public struct CommandResult: Sendable {
    public let output: String
    /// Whether the command was stopped for running past its time limit.
    public let timedOut: Bool
    /// The process exit status, or -1 when the command could not be started at all.
    public let exitStatus: Int32

    public init(output: String, timedOut: Bool, exitStatus: Int32) {
        self.output = output
        self.timedOut = timedOut
        self.exitStatus = exitStatus
    }
}

/// A runner for command-line tools that keeps them off the main thread and returns combined output.
public enum CommandRunner {
    /// The state one running process shares between the timer and the reader.
    private final class RunState: @unchecked Sendable {
        let process: Process
        private let lock = NSLock()
        private var stopped = false
        private var cancelled = false

        init(_ process: Process) {
            self.process = process
        }

        var timedOut: Bool {
            lock.withLock { stopped }
        }

        func cancel() {
            lock.withLock { cancelled = true }
            stop()
        }

        /// Stops a process that was cancelled before it had started.
        func didStart() {
            if lock.withLock({ cancelled }) {
                stop()
            }
        }

        func stop() {
            guard process.isRunning else {
                return
            }

            lock.withLock { stopped = true }
            process.terminate()
            // A stubborn process gets two seconds, then is killed.
            DispatchQueue.global().asyncAfter(deadline: .now() + 2) { [process] in
                if process.isRunning {
                    kill(process.processIdentifier, SIGKILL)
                }
            }
        }
    }

    public static func run(
        _ path: String, _ arguments: [String], timeout: TimeInterval = 60,
        environment: [String: String] = [:]
    ) async -> String {
        await runChecked(path, arguments, timeout: timeout, environment: environment).output
    }

    /// Reports whether the limit was hit, so a stopped command's partial output is never mistaken
    /// for an answer.
    public static func runChecked(
        _ path: String, _ arguments: [String], timeout: TimeInterval = 60,
        environment: [String: String] = [:]
    ) async -> CommandResult {
        let process = Process()
        let state = RunState(process)

        // The detached task never sees its parent's cancellation, so it is forwarded by hand.
        // Without it a page that is left keeps its `du` and `find` running for up to a minute.
        return await withTaskCancellationHandler {
            await Task.detached(priority: .utility) {
                process.executableURL = URL(fileURLWithPath: path)
                process.arguments = arguments
                if !environment.isEmpty {
                    process.environment = ProcessInfo.processInfo.environment.merging(environment) {
                        $1
                    }
                }

                let pipe = Pipe()
                process.standardOutput = pipe
                process.standardError = pipe

                do {
                    try process.run()
                } catch {
                    Log.commands.error(
                        "Could not start \(path, privacy: .public): \(error.localizedDescription, privacy: .public)"
                    )

                    return CommandResult(output: "", timedOut: false, exitStatus: -1)
                }

                state.didStart()
                DispatchQueue.global().asyncAfter(deadline: .now() + timeout) { state.stop() }

                // Read before waiting so a full pipe buffer cannot deadlock.
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                if state.timedOut {
                    Log.commands.notice(
                        "Stopped \(path, privacy: .public) after \(Int(timeout)) seconds")
                }

                return CommandResult(
                    output: String(data: data, encoding: .utf8) ?? "", timedOut: state.timedOut,
                    exitStatus: process.terminationStatus)
            }.value
        } onCancel: {
            state.cancel()
        }
    }
}
