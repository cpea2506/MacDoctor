import MacDoctorCore

/// Network services, such as VPNs, and the ones left behind by apps that were removed.
extension SystemModel {
    func loadNetworkServices() async {
        isLoadingNetwork = true
        defer { isLoadingNetwork = false }

        let output = await CommandRunner.run(
            "/usr/sbin/networksetup", ["-listnetworkserviceorder"], timeout: 20)
        let services = NetworkServices.parse(output)
        let owners = Set(services.compactMap(\.ownerBundleID))
        let found = await lookUpInstalled(owners)
        networkServices = services
        staleNetworkServices = Set(
            services.filter { service in
                guard let owner = service.ownerBundleID else {
                    return false
                }
                return found.paths[owner] == nil && !found.spotlight.contains(owner)
            }.map(\.name))
        networkLoaded = true
    }

    /// Removes the chosen stale services behind one administrator prompt, then reads the list again.
    func removeNetworkServices(_ names: Set<String>) async {
        let chosen = networkServices.map(\.name).filter {
            names.contains($0) && staleNetworkServices.contains($0)
        }
        guard !chosen.isEmpty else {
            return
        }
        let wording = RemovalWording(
            .remove,
            subject: RemovalWording.subject(
                count: chosen.count, singular: "service", plural: "services"))
        let script = AdminScript.shell(
            NetworkServices.removalCommand(names: chosen),
            prompt: "MacDoctor wants to remove \(chosen.count) network services.")
        let reply = await CommandRunner.run("/usr/bin/osascript", ["-e", script], timeout: 120)
        if reply.contains("error") {
            networkMessage =
                reply.contains("-128") ? "Cancelled." : wording.failure("macOS refused.")
            return
        }
        await loadNetworkServices()
        let remaining = chosen.filter { networkServices.map(\.name).contains($0) }.count
        networkMessage =
            remaining == 0
            ? wording.done
            : "Removed \(chosen.count - remaining) of \(chosen.count). \(remaining) could not be removed."
    }
}
