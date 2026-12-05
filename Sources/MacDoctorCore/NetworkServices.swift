import Foundation

/// One entry of `networksetup -listnetworkserviceorder`. A VPN or other virtual service has no
/// device, and the app that owns it puts its bundle identifier where the hardware port goes, which
/// is how a service left behind by a removed app can be recognised.
public struct NetworkService: Identifiable, Sendable, Equatable {
    public var id: String { name }
    public let name: String
    public let hardwarePort: String
    public let device: String
    public let isDisabled: Bool

    public init(name: String, hardwarePort: String, device: String, isDisabled: Bool) {
        self.name = name
        self.hardwarePort = hardwarePort
        self.device = device
        self.isDisabled = isDisabled
    }

    /// The owning app's bundle identifier, for a virtual service. Nil for real hardware.
    public var ownerBundleID: String? {
        guard device.isEmpty, hardwarePort.split(separator: ".").count >= 3,
            StubBundle.isSafeBundleID(hardwarePort)
        else {
            return nil
        }
        return hardwarePort
    }
}

public enum NetworkServices {
    /// Reads `networksetup -listnetworkserviceorder`: "(1) Name" (or "(*) Name" when disabled),
    /// then "(Hardware Port: X, Device: Y)".
    public static func parse(_ text: String) -> [NetworkService] {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: true)
            .map(String.init)
        var services: [NetworkService] = []
        var index = 0
        while index < lines.count {
            let line = lines[index]
            guard line.hasPrefix("("), let close = line.firstIndex(of: ")"),
                !line.hasPrefix("(Hardware Port:")
            else {
                index += 1
                continue
            }
            let marker = line[line.index(after: line.startIndex)..<close]
            let name = line[line.index(after: close)...]
                .trimmingCharacters(in: .whitespaces)
            var port = ""
            var device = ""
            if index + 1 < lines.count, lines[index + 1].hasPrefix("(Hardware Port:") {
                let detail = lines[index + 1].dropFirst().dropLast()
                let parts = detail.components(separatedBy: ", Device:")
                port = parts[0].replacingOccurrences(of: "Hardware Port:", with: "")
                    .trimmingCharacters(in: .whitespaces)
                device =
                    parts.count > 1 ? parts[1].trimmingCharacters(in: .whitespaces) : ""
                index += 1
            }
            if !name.isEmpty {
                services.append(
                    NetworkService(
                        name: name,
                        hardwarePort: port,
                        device: device,
                        isDisabled: marker == "*"
                    )
                )
            }
            index += 1
        }
        return services
    }

    /// One shell command that removes each named service, each name quoted.
    public static func removalCommand(names: [String]) -> String {
        names.map {
            "/usr/sbin/networksetup -removenetworkservice \(AdminScript.quote($0))"
        }
        .joined(separator: "; ")
    }
}
