import MacDoctorCore
import Testing

struct MaintenanceTests {
    @Test func everyTaskRunsOneAbsoluteCommandWithUniqueId() {
        let tasks = Maintenance.tasks

        #expect(Set(tasks.map(\.id)).count == tasks.count)
        #expect(tasks.allSatisfy { $0.command.hasPrefix("/usr/bin/") })
    }

    @Test func onlyTheSpotlightRebuildNeedsThePassword() {
        let needing = Maintenance.tasks.filter(\.needsAdmin).map(\.id)

        #expect(needing == ["spotlight"])
        #expect(Maintenance.tasks.filter(\.needsAdmin).allSatisfy { !$0.prompt.isEmpty })
    }

    @Test func aCommandRunAsTheUserReportsItsExitStatus() async {
        #expect(await AdminScript.runAsUser("/usr/bin/true") == .success)

        if case .failed = await AdminScript.runAsUser("/usr/bin/false") {
        } else {
            Issue.record("A failing command should report a failure.")
        }
    }
}
