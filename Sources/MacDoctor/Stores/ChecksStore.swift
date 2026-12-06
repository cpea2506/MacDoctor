import Foundation
import MacDoctorCore
import Observation

/// Results of the system checks, in `DoctorChecks.all` order, and the fixes some of them offer.
@Observable
@MainActor
final class ChecksStore {
    var results: [CheckResult] = []
    var ranAt: Date?
    var isChecking = false
    var running: Set<String> = []
    var fixMessages: [String: String] = [:]

    func run(_ check: DoctorCheck) async {
        running.insert(check.id)
        defer { running.remove(check.id) }
        let result = await check.run()
        let order = DoctorChecks.all.map(\.id)
        results = (results.filter { $0.id != check.id } + [result])
            .sorted { order.firstIndex(of: $0.id)! < order.firstIndex(of: $1.id)! }
    }

    /// Runs the check's fix as the user or behind one password prompt, then measures what came
    /// back rather than promising it.
    func fix(_ check: DoctorCheck) async {
        guard let fix = check.fix else {
            return
        }

        fixMessages[check.id] = nil

        let before = DiskStore.rawAvailableBytes()

        switch await run(fix) {
        case .success:
            fixMessages[check.id] = fix.done

            if fix.measuresFreedSpace {
                let freed = max(0, DiskStore.rawAvailableBytes() - before)
                fixMessages[check.id] = "\(fix.done) Free space grew by \(formatBytes(freed))."
            }

            await run(check)
        case .cancelled:
            fixMessages[check.id] = "Cancelled."
        case .failed(let reason):
            fixMessages[check.id] = "That did not work: \(reason)"
        }
    }

    private func run(_ fix: CheckFix) async -> AdminScript.Outcome {
        if fix.needsAdmin {
            return await AdminScript.run(fix.command, prompt: fix.prompt)
        }

        let result = await CommandRunner.runChecked("/bin/sh", ["-c", fix.command])

        return result.timedOut
            ? .failed("It took too long.")
            : AdminScript.outcome(status: result.exitStatus, output: result.output)
    }

    func runAll() async {
        isChecking = true
        defer { isChecking = false }
        results = []
        let order = DoctorChecks.all.map(\.id)
        await withTaskGroup(of: CheckResult.self) { group in
            for check in DoctorChecks.all {
                group.addTask { await check.run() }
            }

            for await result in group {
                results.append(result)
                results.sort { order.firstIndex(of: $0.id)! < order.firstIndex(of: $1.id)! }
            }
        }
        ranAt = Date()
    }
}
