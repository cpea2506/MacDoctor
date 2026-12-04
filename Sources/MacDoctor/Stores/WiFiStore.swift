import MacDoctorCore
import Observation

/// The Wi-Fi networks this Mac remembers, and forgetting the ones that are no longer used.
@Observable
@MainActor
final class WiFiStore {
    /// Wi-Fi networks this Mac remembers, and which one it is connected to now.
    var saved: [String] = []
    var connectedName: String?
    var adapter: String?
    var isLoaded = false
    var isLoading = false
    var message: String?

    func load() async {
        isLoading = true
        defer { isLoading = false }

        let ports = await CommandRunner.run(
            "/usr/sbin/networksetup", ["-listallhardwareports"], timeout: 10)
        guard let device = WiFiNetworks.device(fromHardwarePorts: ports) else {
            adapter = nil
            saved = []
            isLoaded = true
            return
        }
        adapter = device
        async let list = CommandRunner.run(
            "/usr/sbin/networksetup", ["-listpreferredwirelessnetworks", device], timeout: 20)
        async let profiler = CommandRunner.run(
            "/usr/sbin/system_profiler", ["SPAirPortDataType"], timeout: 30)
        saved = WiFiNetworks.names(fromList: await list)
        connectedName = WiFiNetworks.connected(fromProfiler: await profiler)
        isLoaded = true
    }

    /// Forgets the chosen networks behind one administrator prompt. The connected one is never
    /// touched. The list is read again afterwards, so the message reports what really went.
    func remove(_ names: Set<String>) async {
        guard let device = adapter else {
            return
        }
        let chosen = saved.filter { names.contains($0) && $0 != connectedName }
        guard !chosen.isEmpty else {
            return
        }
        let wording = RemovalWording(
            .remove,
            subject: RemovalWording.subject(
                count: chosen.count, singular: "network", plural: "networks"))
        let outcome = await AdminScript.run(
            WiFiNetworks.removalCommand(device: device, names: chosen),
            prompt: "MacDoctor wants to forget \(chosen.count) Wi-Fi networks.")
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
        let remaining = chosen.filter { saved.contains($0) }.count
        let gone = chosen.count - remaining
        message =
            remaining == 0
            ? wording.done
            : gone == 0
                ? "macOS did not forget them. They may have returned from iCloud Keychain."
                : "Removed \(gone) of \(chosen.count). \(remaining) came back or could not be removed."
    }
}
