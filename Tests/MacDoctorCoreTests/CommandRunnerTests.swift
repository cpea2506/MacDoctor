import Foundation
import MacDoctorCore
import Testing

struct CommandRunnerTests {
    @Test func stopsACommandThatRunsTooLong() async {
        let clock = ContinuousClock()
        var result: CommandResult?
        let elapsed = await clock.measure {
            result = await CommandRunner.runChecked("/bin/sleep", ["5"], timeout: 0.3)
        }
        #expect(result?.timedOut == true)
        #expect(elapsed < .seconds(3))
    }

    @Test func returnsOutputOfAFastCommand() async {
        let result = await CommandRunner.runChecked("/bin/echo", ["hello"], timeout: 5)
        #expect(result.timedOut == false)
        #expect(result.output.trimmingCharacters(in: .whitespacesAndNewlines) == "hello")
    }

    @Test func stopsTheProcessWhenTheTaskIsCancelled() async {
        let clock = ContinuousClock()
        let elapsed = await clock.measure {
            let task = Task { await CommandRunner.runChecked("/bin/sleep", ["30"], timeout: 60) }
            try? await Task.sleep(for: .milliseconds(300))
            task.cancel()
            _ = await task.value
        }
        #expect(elapsed < .seconds(5))
    }

    @Test func measuresPathsInTheOrderGiven() async {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(
            "SizesTest-\(UUID().uuidString)")
        let small = root.appendingPathComponent("small")
        let large = root.appendingPathComponent("large")
        try? FileManager.default.createDirectory(at: small, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: large, withIntermediateDirectories: true)
        try? Data(count: 1_000_000).write(to: large.appendingPathComponent("file"))
        defer { try? FileManager.default.removeItem(at: root) }

        let sizes = await FileSize.sizes(of: [large, small], workers: 2)
        #expect((sizes[0] ?? 0) > (sizes[1] ?? 0))
    }
}
