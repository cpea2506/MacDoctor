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
}
