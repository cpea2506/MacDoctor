import Foundation
import MacDoctorCore
import Observation

/// Results of the system checks, in `DoctorChecks.all` order, and the one fix that needs the
/// administrator password.
@Observable
@MainActor
final class ChecksStore {
    var results: [CheckResult] = []
    var ranAt: Date?
    var isChecking = false
    var running: Set<String> = []
    var thinMessage: String?

    func run(_ check: DoctorCheck) async {
        running.insert(check.id)
        defer { running.remove(check.id) }
        let result = await check.run()
        let order = DoctorChecks.all.map(\.id)
        results = (results.filter { $0.id != check.id } + [result])
            .sorted { order.firstIndex(of: $0.id)! < order.firstIndex(of: $1.id)! }
    }

    /// Thins the local snapshots through one password prompt and reports the space that came back,
    /// measured rather than promised.
    func thinSnapshots() async {
        thinMessage = nil

        let before = DiskStore.rawAvailableBytes()

        switch await AdminScript.run(
            DoctorChecks.thinSnapshotsCommand,
            prompt: "MacDoctor wants to delete old local snapshots.")
        {
        case .success:
            let freed = max(0, DiskStore.rawAvailableBytes() - before)
            thinMessage = "Deleted old local snapshots. Free space grew by \(formatBytes(freed))."
            HistoryStore.shared.record(
                page: "Local Snapshots", kind: .delete, count: 1, bytes: freed,
                names: ["Local snapshots"])

            if let check = DoctorChecks.all.first(where: { $0.id == "snapshots" }) {
                await run(check)
            }
        case .cancelled:
            thinMessage = "Cancelled."
        case .failed(let reason):
            thinMessage = RemovalWording(.delete, subject: "old local snapshots").failure(reason)
        }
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
