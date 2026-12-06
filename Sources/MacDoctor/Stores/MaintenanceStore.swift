import Foundation
import MacDoctorCore
import Observation

/// The rebuilds on the Maintenance page and what the last run of each said.
@Observable
@MainActor
final class MaintenanceStore {
    var running: String?
    var messages: [String: String] = [:]

    func run(_ task: MaintenanceTask) async {
        running = task.id
        messages[task.id] = nil
        defer { running = nil }

        let outcome =
            task.needsAdmin
            ? await AdminScript.run(task.command, prompt: task.prompt)
            : await AdminScript.runAsUser(task.command)

        switch outcome {
        case .success:
            messages[task.id] = task.done
        case .cancelled:
            messages[task.id] = "Cancelled."
        case .failed(let reason):
            messages[task.id] = "That did not work: \(reason)"
        }
    }
}
