import Foundation
import MacDoctorCore
import Observation

/// Results of the read-only system checks, in `DoctorChecks.all` order.
@Observable
@MainActor
final class ChecksStore {
    var results: [CheckResult] = []
    var ranAt: Date?
    var isChecking = false
    var running: Set<String> = []

    func run(_ check: DoctorCheck) async {
        running.insert(check.id)
        defer { running.remove(check.id) }
        let result = await check.run()
        let order = DoctorChecks.all.map(\.id)
        results = (results.filter { $0.id != check.id } + [result])
            .sorted { order.firstIndex(of: $0.id)! < order.firstIndex(of: $1.id)! }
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
                results.sort {
                    order.firstIndex(of: $0.id)! < order.firstIndex(of: $1.id)!
                }
            }
        }
        ranAt = Date()
    }
}
