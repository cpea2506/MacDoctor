import Foundation

public enum CheckStatus: Sendable {
    case ok, warn, critical, skipped
}

public struct CheckResult: Identifiable, Sendable {
    public let id: String
    public let title: String
    public let icon: String
    public let section: String
    public let status: CheckStatus
    public let summary: String
    public let details: String
    public let ranAt: Date

    public init(
        id: String, title: String, icon: String, section: String, status: CheckStatus,
        summary: String,
        details: String, ranAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.icon = icon
        self.section = section
        self.status = status
        self.summary = summary
        self.details = details
        self.ranAt = ranAt
    }
}

/// One read-only diagnostic: run `tool args`, then turn its output into a status and a one-line summary.
public struct DoctorCheck: Sendable {
    public let id: String
    public let title: String
    public let icon: String
    public let section: String
    public let about: String
    /// What to do when the check is not green, and the command that does it (if there is one).
    public let remedy: String
    public var remedyCommand: String?
    public let tool: String
    public let args: [String]
    public let parse: @Sendable (String) -> (CheckStatus, String)
    /// Network or heavy checks keep a manual Run button. Quick ones refresh themselves.
    public var isSlow = false

    /// Finds `tool` in the usual locations (Homebrew lives outside the default PATH of a GUI app).
    public func locate() -> String? {
        if tool.hasPrefix("/") {
            return FileManager.default.isExecutableFile(atPath: tool) ? tool : nil
        }
        return ["/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/usr/sbin", "/bin", "/sbin"]
            .map { "\($0)/\(tool)" }
            .first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    /// The command as typed in Terminal, for display.
    public var command: String {
        ([(tool as NSString).lastPathComponent] + args).joined(separator: " ")
    }

    public func run() async -> CheckResult {
        func result(_ status: CheckStatus, _ summary: String, _ details: String = "") -> CheckResult
        {
            CheckResult(
                id: id, title: title, icon: icon, section: section, status: status,
                summary: summary,
                details: String(
                    details.trimmingCharacters(in: .whitespacesAndNewlines).prefix(4000)))
        }
        guard let path = locate() else {
            return result(.skipped, "\(tool) is not installed")
        }
        let limit: TimeInterval = isSlow ? 120 : 20
        let run = await CommandRunner.runChecked(path, args, timeout: limit)
        if run.timedOut {
            return result(.skipped, "Timed out after \(Int(limit)) seconds", run.output)
        }
        let (status, summary) = parse(run.output)
        return result(status, summary, run.output)
    }
}

public enum DoctorChecks {
    public static let all: [DoctorCheck] = [
        DoctorCheck(
            id: "sip", title: "System Integrity Protection", icon: "lock.shield",
            section: "Security",
            about:
                "Blocks even root from modifying protected system files. Turning it off is rarely needed and weakens macOS.",
            remedy:
                "Restart into Recovery (hold the power button), open Terminal from the Utilities menu and run the command.",
            remedyCommand: "csrutil enable",
            tool: "csrutil", args: ["status"], parse: sip),
        DoctorCheck(
            id: "gatekeeper", title: "Gatekeeper", icon: "checkmark.shield", section: "Security",
            about:
                "Checks that apps are signed and notarized before they run. Disabled means any app can launch unchecked.",
            remedy: "Turn Gatekeeper back on so unsigned apps are checked before they run.",
            remedyCommand: "sudo spctl --global-enable",
            tool: "spctl", args: ["--status"], parse: gatekeeper),
        DoctorCheck(
            id: "filevault", title: "FileVault", icon: "key.fill", section: "Security",
            about:
                "Encrypts the whole disk so a lost or stolen Mac cannot be read without your password.",
            remedy:
                "Open System Settings > Privacy & Security > FileVault and turn it on. Keep the recovery key somewhere safe.",
            tool: "fdesetup", args: ["status"], parse: fileVault),
        DoctorCheck(
            id: "firewall", title: "Firewall", icon: "flame", section: "Security",
            about:
                "Blocks unwanted incoming network connections. Off is common on home networks but worth knowing.",
            remedy: "Open System Settings > Network > Firewall and switch it on.",
            tool: "/usr/libexec/ApplicationFirewall/socketfilterfw", args: ["--getglobalstate"],
            parse: firewall),
        DoctorCheck(
            id: "brew-doctor", title: "Homebrew Doctor", icon: "mug", section: "Software",
            about:
                "Runs brew doctor: finds broken links, stale tools and config that can break Homebrew builds.",
            remedy: "Read each warning under Raw output. Updating and cleaning fixes most of them.",
            remedyCommand: "brew update && brew cleanup",
            tool: "brew", args: ["doctor"], parse: brewDoctor, isSlow: true),
        DoctorCheck(
            id: "brew-outdated", title: "Homebrew Updates", icon: "arrow.triangle.2.circlepath",
            section: "Software",
            about: "Formulae and casks with a newer version. Update with brew upgrade.",
            remedy:
                "Upgrade everything Homebrew installed. Check the list first if you pin versions.",
            remedyCommand: "brew upgrade",
            tool: "brew", args: ["outdated", "--quiet"], parse: outdated, isSlow: true),
        DoctorCheck(
            id: "mas", title: "App Store Updates", icon: "app.badge", section: "Software",
            about: "Mac App Store apps with updates, via the optional mas tool (brew install mas).",
            remedy: "Install the pending App Store updates.", remedyCommand: "mas upgrade",
            tool: "mas", args: ["outdated"], parse: outdated, isSlow: true),
        DoctorCheck(
            id: "macos", title: "macOS Updates", icon: "apple.logo", section: "Software",
            about:
                "Asks Apple for pending macOS and security updates. Needs a network connection and can be slow.",
            remedy: "Open System Settings > General > Software Update, or install from Terminal.",
            remedyCommand: "softwareupdate -i -a",
            tool: "softwareupdate", args: ["-l"], parse: macOSUpdates, isSlow: true),
        DoctorCheck(
            id: "clt", title: "Command Line Tools", icon: "hammer", section: "Software",
            about:
                "Compilers and developer tools that Homebrew and many build scripts need. Install with xcode-select --install.",
            remedy: "Install the Apple command line tools. A system dialog will guide you.",
            remedyCommand: "xcode-select --install",
            tool: "xcode-select", args: ["-p"], parse: commandLineTools),
        DoctorCheck(
            id: "battery", title: "Battery", icon: "battery.75percent", section: "Hardware",
            about:
                "Cycle count, condition and maximum capacity. Below 80% capacity Apple considers the battery worn.",
            remedy:
                "Check System Settings > Battery > Battery Health. A worn battery can be serviced by Apple.",
            tool: "system_profiler", args: ["SPPowerDataType"], parse: battery),
        DoctorCheck(
            id: "smart", title: "Disk SMART", icon: "internaldrive", section: "Hardware",
            about: "The drive's own health report. Anything other than Verified means back up now.",
            remedy:
                "Back up now with Time Machine, then contact Apple Support. A failing drive can stop without warning.",
            tool: "diskutil", args: ["info", "/"], parse: smart),
        DoctorCheck(
            id: "storage", title: "Disk Space", icon: "externaldrive", section: "Hardware",
            about:
                "A nearly full startup disk is the first cause Apple lists for a slow Mac. macOS needs free space for swap and caches.",
            remedy:
                "Open Clean to remove caches, then Disk to find the biggest files and folders.",
            tool: "df", args: ["-k", "/System/Volumes/Data"], parse: storage),
        DoctorCheck(
            id: "snapshots", title: "Local Snapshots", icon: "camera.metering.unknown",
            section: "Hardware",
            about:
                "Time Machine keeps local snapshots on the startup disk. They can look like missing space, but macOS removes them by itself when it needs room, so this only reports how many exist.",
            remedy: "macOS removes them on its own when it needs space.",
            tool: "tmutil", args: ["listlocalsnapshots", "/"], parse: snapshots),
        DoctorCheck(
            id: "uptime", title: "Uptime", icon: "clock", section: "Hardware",
            about:
                "Long uptime delays security updates and lets memory leaks pile up. A restart clears both.",
            remedy: "Restart when it suits you. It applies updates and frees leaked memory.",
            tool: "sysctl", args: ["-n", "kern.boottime"], parse: { uptime(from: $0) }),
        DoctorCheck(
            id: "timemachine", title: "Time Machine", icon: "clock.arrow.circlepath",
            section: "Hardware",
            about: "When the last Time Machine backup finished. May need Full Disk Access to read.",
            remedy: "Open System Settings > General > Time Machine and press Back Up Now.",
            tool: "tmutil", args: ["latestbackup"], parse: { timeMachine(from: $0) }),
    ]

    // MARK: - Parsers (pure, tested)

    public static func sip(_ text: String) -> (CheckStatus, String) {
        text.contains("enabled") ? (.ok, "Enabled") : (.critical, "Disabled")
    }

    public static func gatekeeper(_ text: String) -> (CheckStatus, String) {
        text.contains("assessments enabled") ? (.ok, "Enabled") : (.critical, "Disabled")
    }

    public static func fileVault(_ text: String) -> (CheckStatus, String) {
        text.contains("FileVault is On") ? (.ok, "On") : (.warn, "Off. Your disk is not encrypted")
    }

    public static func firewall(_ text: String) -> (CheckStatus, String) {
        if text.contains("disabled") {
            return (.warn, "Off")
        }
        return text.contains("enabled") ? (.ok, "On") : (.skipped, "Unknown")
    }

    public static func brewDoctor(_ text: String) -> (CheckStatus, String) {
        if text.contains("ready to brew") {
            return (.ok, "Ready to brew")
        }
        let count = text.split(separator: "\n").filter { $0.hasPrefix("Warning:") }.count
        return (
            .warn, count == 0 ? "Reported problems" : "\(count) warning\(count == 1 ? "" : "s")"
        )
    }

    /// Shared by `brew outdated --quiet` and `mas outdated`: one outdated item per line.
    public static func outdated(_ text: String) -> (CheckStatus, String) {
        let lines = text.split(separator: "\n").map(String.init).filter {
            !$0.hasPrefix("Warning") && !$0.isEmpty
        }
        if lines.isEmpty {
            return (.ok, "Everything is up to date")
        }
        let names = lines.prefix(4).map { $0.split(separator: " ").first.map(String.init) ?? $0 }
        let more = lines.count > 4 ? " …" : ""
        return (.warn, "\(lines.count) outdated: \(names.joined(separator: ", "))\(more)")
    }

    public static func macOSUpdates(_ text: String) -> (CheckStatus, String) {
        if text.contains("No new software available") {
            return (.ok, "Up to date")
        }
        let count = text.split(separator: "\n").filter { $0.hasPrefix("* ") }.count
        return count == 0
            ? (.skipped, "Could not check")
            : (.warn, "\(count) update\(count == 1 ? "" : "s") available")
    }

    public static func commandLineTools(_ text: String) -> (CheckStatus, String) {
        text.hasPrefix("/")
            ? (.ok, text.trimmingCharacters(in: .whitespacesAndNewlines)) : (.warn, "Not installed")
    }

    public static func battery(_ text: String) -> (CheckStatus, String) {
        func field(_ label: String) -> String? {
            text.split(separator: "\n")
                .first { $0.contains("\(label):") }
                .map {
                    $0.split(separator: ":", maxSplits: 1)[1].trimmingCharacters(in: .whitespaces)
                }
        }
        guard let cycles = field("Cycle Count").flatMap(Int.init) else {
            return (.skipped, "No battery")
        }
        let condition = field("Condition") ?? "Unknown"
        let capacity = field("Maximum Capacity").flatMap { Int($0.filter(\.isNumber)) }
        let summary =
            "\(condition) · \(cycles) cycles" + (capacity.map { " · \($0)% capacity" } ?? "")
        let bad = condition != "Normal" || (capacity ?? 100) < 80 || cycles > 1000
        return (bad ? .warn : .ok, summary)
    }

    public static func smart(_ text: String) -> (CheckStatus, String) {
        guard
            let line = text.split(separator: "\n").first(where: { $0.contains("SMART Status:") }),
            let value = line.split(separator: ":", maxSplits: 1).last?.trimmingCharacters(
                in: .whitespaces)
        else {
            return (.skipped, "Not reported")
        }
        if value == "Verified" {
            return (.ok, "Verified")
        }
        return value.contains("Not Supported") ? (.skipped, "Not supported") : (.critical, value)
    }

    public static func storage(_ text: String) -> (CheckStatus, String) {
        var report = DiskReport()
        SystemParsers.parseVolume(text, into: &report)
        guard report.totalBytes > 0 else {
            return (.skipped, "Unknown")
        }
        let freeFraction = Double(report.freeBytes) / Double(report.totalBytes)
        let summary =
            "\(formatBytes(report.freeBytes)) free of \(formatBytes(report.totalBytes)) "
            + "(\(Int((freeFraction * 100).rounded()))%)"
        if freeFraction < 0.05 {
            return (.critical, summary)
        }
        return (freeFraction < 0.10 ? .warn : .ok, summary)
    }

    public static func snapshots(_ text: String) -> (CheckStatus, String) {
        guard text.contains("Snapshots for disk") else {
            return (.skipped, "Not available")
        }
        let count = text.split(separator: "\n").filter { $0.hasPrefix("com.apple.") }.count
        return count == 0
            ? (.ok, "None")
            : (.ok, "\(count) held. macOS frees them when it needs space")
    }

    public static func uptime(from text: String, now: Date = Date()) -> (CheckStatus, String) {
        guard
            let range = text.range(of: "sec = "),
            let sec = Double(text[range.upperBound...].prefix(while: \.isNumber))
        else {
            return (.skipped, "Unknown")
        }
        let days = Int(now.timeIntervalSince1970 - sec) / 86_400
        let summary =
            days == 0 ? "Restarted today" : "\(days) day\(days == 1 ? "" : "s") since last restart"
        return (days > 14 ? .warn : .ok, summary)
    }

    public static func timeMachine(from text: String, now: Date = Date()) -> (CheckStatus, String) {
        guard
            let name = text.split(separator: "\n").last.map({ ($0 as NSString).lastPathComponent }),
            name.count >= 10, name.first?.isNumber == true
        else {
            return (.warn, "No backup found")
        }
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        guard let date = formatter.date(from: String(name.prefix(10))) else {
            return (.skipped, name)
        }
        let days = Int(now.timeIntervalSince(date)) / 86_400
        return (days > 14 ? .warn : .ok, "Last backup \(days) day\(days == 1 ? "" : "s") ago")
    }
}
