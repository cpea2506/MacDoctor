import MacDoctorCore

/// The Wi-Fi networks this Mac remembers, and forgetting the ones you no longer use.
extension SystemModel {
    func loadWiFi() async {
        isLoadingWiFi = true
        defer { isLoadingWiFi = false }

        let ports = await CommandRunner.run(
            "/usr/sbin/networksetup", ["-listallhardwareports"], timeout: 10)
        guard let device = WiFiNetworks.device(fromHardwarePorts: ports) else {
            wifiDevice = nil
            wifiNetworks = []
            wifiLoaded = true
            return
        }
        wifiDevice = device
        async let list = CommandRunner.run(
            "/usr/sbin/networksetup", ["-listpreferredwirelessnetworks", device], timeout: 20)
        async let profiler = CommandRunner.run(
            "/usr/sbin/system_profiler", ["SPAirPortDataType"], timeout: 30)
        wifiNetworks = WiFiNetworks.names(fromList: await list)
        wifiConnected = WiFiNetworks.connected(fromProfiler: await profiler)
        wifiLoaded = true
    }

    /// Forgets the chosen networks behind one administrator prompt. The connected one is never
    /// touched. The list is read again afterwards, so the message reports what really went.
    func removeWiFi(_ names: Set<String>) async {
        guard let device = wifiDevice else {
            return
        }
        let chosen = wifiNetworks.filter { names.contains($0) && $0 != wifiConnected }
        guard !chosen.isEmpty else {
            return
        }
        let wording = RemovalWording(
            .remove,
            subject: RemovalWording.subject(
                count: chosen.count, singular: "network", plural: "networks"))
        let script = AdminScript.shell(
            WiFiNetworks.removalCommand(device: device, names: chosen),
            prompt: "MacDoctor wants to forget \(chosen.count) Wi-Fi networks.")
        let reply = await CommandRunner.run("/usr/bin/osascript", ["-e", script], timeout: 120)
        if reply.contains("error") {
            wifiMessage =
                reply.contains("-128") ? "Cancelled." : wording.failure("macOS refused.")
            return
        }
        await loadWiFi()
        let remaining = chosen.filter { wifiNetworks.contains($0) }.count
        let gone = chosen.count - remaining
        wifiMessage =
            remaining == 0
            ? wording.done
            : gone == 0
                ? "macOS did not forget them. They may have returned from iCloud Keychain."
                : "Removed \(gone) of \(chosen.count). \(remaining) came back or could not be removed."
    }
}
