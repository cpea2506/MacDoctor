import Foundation

/// The Wi-Fi networks this Mac remembers, and how to forget some of them.
public enum WiFiNetworks {
    /// The Wi-Fi device (such as `en0`) from `networksetup -listallhardwareports`.
    public static func device(fromHardwarePorts text: String) -> String? {
        for block in text.components(separatedBy: "\n\n") {
            let lines = block.split(separator: "\n").map(String.init)
            guard lines.contains(where: { $0 == "Hardware Port: Wi-Fi" }),
                let device = lines.first(where: { $0.hasPrefix("Device: ") })
            else {
                continue
            }
            let name = String(device.dropFirst("Device: ".count))
            return isSafeDevice(name) ? name : nil
        }
        return nil
    }

    /// A device name such as `en0`. It ends up in a shell command, so it must be plain.
    public static func isSafeDevice(_ name: String) -> Bool {
        name.hasPrefix("en") && name.count > 2 && name.dropFirst(2).allSatisfy(\.isNumber)
    }

    /// The names from `networksetup -listpreferredwirelessnetworks <device>`: a header line, then one
    /// tab-indented name per line.
    public static func names(fromList text: String) -> [String] {
        text.split(separator: "\n", omittingEmptySubsequences: true)
            .filter { $0.hasPrefix("\t") }
            .map { String($0.dropFirst()) }
            .filter { !$0.isEmpty }
    }

    /// The network this Mac is connected to, from `system_profiler SPAirPortDataType`. That is the
    /// reliable source: `networksetup -getairportnetwork` says "not associated" even when connected.
    /// Nil when there is none, or when macOS hides the name ("<redacted>").
    public static func connected(fromProfiler text: String) -> String? {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
        guard let index = lines.firstIndex(where: { $0.contains("Current Network Information:") }),
            index + 1 < lines.count
        else {
            return nil
        }
        var name = lines[index + 1].trimmingCharacters(in: .whitespaces)
        guard name.hasSuffix(":") else {
            return nil
        }
        name.removeLast()
        return name.isEmpty || name == "<redacted>" ? nil : name
    }

    /// One shell command that forgets every network in `names`, each one quoted.
    public static func removalCommand(device: String, names: [String]) -> String {
        names.map {
            "/usr/sbin/networksetup -removepreferredwirelessnetwork \(device) \(AdminScript.quote($0))"
        }.joined(separator: "; ")
    }
}
