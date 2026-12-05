import MacDoctorCore
import Observation

/// Network services, such as VPNs, and the ones left behind by apps that were removed.
@Observable
@MainActor
final class NetworkStore {
    /// Network services, and the names of the ones whose owning app can no longer be found.
    var entries: [NetworkService] = []
    var stale: Set<String> = []
    var isLoaded = false
    var isLoading = false
    var message: String?

    func load() async {
        guard !isLoading else {
            return
        }
        isLoading = true
        defer { isLoading = false }

        let output = await CommandRunner.run(
            "/usr/sbin/networksetup",
            ["-listnetworkserviceorder"],
            timeout: 20
        )
        let services = NetworkServices.parse(output)
        let owners = Set(services.compactMap(\.ownerBundleID))
        let found = await InstalledApps.lookUp(owners)
        entries = services
        stale = Set(
            services.filter { service in
                guard let owner = service.ownerBundleID else {
                    return false
                }
                return !found.isInstalled(owner)
            }
            .map(\.name)
        )
        isLoaded = true
    }

    /// Removes the chosen stale services behind one administrator prompt, then reads the list again.
    func remove(_ names: Set<String>) async {
        let chosen = entries.map(\.name)
            .filter {
                names.contains($0) && stale.contains($0)
            }
        guard !chosen.isEmpty else {
            return
        }
        let wording = RemovalWording(
            .remove,
            subject: RemovalWording.subject(
                count: chosen.count,
                singular: "service",
                plural: "services"
            )
        )
        let outcome = await AdminScript.run(
            NetworkServices.removalCommand(names: chosen),
            prompt: "MacDoctor wants to remove \(chosen.count) network services."
        )
        switch outcome {
        case .success:
            break
        case .cancelled:
            message = "Cancelled."
            return
        case .failed(let reason):
            message = wording.failure(reason)
            return
        }
        await load()
        let remaining = chosen.filter { entries.map(\.name).contains($0) }.count
        message =
            remaining == 0
            ? wording.done
            : "Removed \(chosen.count - remaining) of \(chosen.count). \(remaining) could not be removed."
    }
}
