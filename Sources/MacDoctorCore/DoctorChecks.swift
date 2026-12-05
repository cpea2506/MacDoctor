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

/// One read-only diagnostic that turns the output of `tool args` into a status and a one-line
/// summary.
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
    /// Whether the check needs a manual Run button because it uses the network or is heavy.
    public var isSlow = false

    /// Looks in the usual locations because Homebrew lives outside the default PATH of a GUI app.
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
        let run = await CommandRunner.runChecked(
            path, args, timeout: limit,
            environment: tool == "brew" ? HomebrewEnvironment.variables() : [:])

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
            id: "clt", title: "Command Line Tools", icon: "hammer", section: "Software",
            about:
                "Compilers and developer tools that Homebrew and many build scripts need. Install with xcode-select --install.",
            remedy: "Install the Apple command line tools. A system dialog will guide you.",
            remedyCommand: "xcode-select --install",
            tool: "xcode-select", args: ["-p"], parse: commandLineTools),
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
            id: "pending-removal", title: "Pending Removals", icon: "restart.circle",
            section: "Software",
            about:
                "System extensions that were uninstalled but are still waiting for a restart to disappear. Until then they stay loaded.",
            remedy: "Restart your Mac to finish removing them.",
            tool: "systemextensionsctl", args: ["list"], parse: pendingRemovals),
        DoctorCheck(
            id: "snapshots", title: "Local Snapshots", icon: "camera.metering.unknown",
            section: "Hardware",
            about:
                "Time Machine keeps local snapshots on the startup disk. They can look like missing space, but macOS removes them within about a day or when it needs room. One older than that was left behind.",
            remedy:
                "Remove the old snapshots. Time Machine keeps its backups, and only the local copies on this disk go.",
            remedyCommand: "sudo \(thinSnapshotsCommand)",
            tool: "tmutil", args: ["listlocalsnapshots", "/"], parse: { snapshots($0) }),
        DoctorCheck(
            id: "spotlight", title: "Spotlight Index", icon: "magnifyingglass",
            section: "Software",
            about:
                "Spotlight search needs its index. With indexing off, new files are never found and Finder search stays empty.",
            remedy:
                "Turn indexing on. macOS rebuilds the index in the background, which uses the processor and disk for a while.",
            remedyCommand: "sudo mdutil -i on /",
            tool: "mdutil", args: ["-s", "/"], parse: spotlight),
        DoctorCheck(
            id: "quarantine", title: "Download History", icon: "arrow.down.circle",
            section: "Security",
            about:
                "macOS keeps a database of every file you have downloaded. It only grows, so a large one is old history, not a fault.",
            remedy:
                "Forget the history. Files and their quarantine flags are not touched. Quit browsers and mail apps first.",
            remedyCommand:
                "sqlite3 ~/Library/Preferences/com.apple.LaunchServices.QuarantineEventsV2 \"DELETE FROM LSQuarantineEvent; VACUUM;\"",
            tool: "du", args: ["-k", quarantineDatabase], parse: downloadHistory),
        DoctorCheck(
            id: "uptime", title: "Uptime", icon: "clock", section: "Hardware",
            about:
                "Long uptime delays security updates and lets memory leaks pile up. A restart clears both.",
            remedy: "Restart when it suits you. It applies updates and frees leaked memory.",
            tool: "sysctl", args: ["-n", "kern.boottime"], parse: { uptime(from: $0) }),
    ]

    /// Where macOS keeps the list of downloads.
    static let quarantineDatabase =
        NSHomeDirectory() + "/Library/Preferences/com.apple.LaunchServices.QuarantineEventsV2"

    public static func spotlight(_ text: String) -> (CheckStatus, String) {
        if text.contains("Indexing disabled") || text.contains("Indexing and searching disabled") {
            return (.warn, "Indexing is off, so search will not find new files")
        }

        return text.contains("Indexing enabled")
            ? (.ok, "Indexing is on")
            : (.skipped, "Not available")
    }

    public static func downloadHistory(_ text: String) -> (CheckStatus, String) {
        guard
            let kilobytes = text.split(separator: "\n").lazy
                .compactMap({ $0.split(separator: "\t").first.flatMap { Int($0) } }).first
        else {
            return (.skipped, "No history found")
        }

        let summary = "\(formatBytes(Int64(kilobytes) * 1024)) of download history"

        return kilobytes > 50 * 1024 ? (.warn, summary) : (.ok, summary)
    }

    public static func sip(_ text: String) -> (CheckStatus, String) {
        text.contains("enabled") ? (.ok, "Enabled") : (.critical, "Disabled")
    }

    public static func brewDoctor(_ text: String) -> (CheckStatus, String) {
        if text.contains("ready to brew") {
            return (.ok, "Ready to brew")
        }

        let count = text.split(separator: "\n").filter { $0.hasPrefix("Warning:") }.count

        return (
            .warn, count == 0 ? "Reported problems" : counted(count, "warning")
        )
    }

    /// Serves both `brew outdated --quiet` and `mas outdated`, which print one outdated item per
    /// line.
    public static func outdated(_ text: String) -> (CheckStatus, String) {
        let lines = text.split(separator: "\n").map(String.init).filter {
            // Homebrew prints progress such as "==> Auto-updating" and "✔ Fetched" with the names.
            !$0.hasPrefix("Warning") && !$0.hasPrefix("==>") && !$0.hasPrefix("✔") && !$0.isEmpty
        }

        if lines.isEmpty {
            return (.ok, "Everything is up to date")
        }

        let names = lines.prefix(4).map { $0.split(separator: " ").first.map(String.init) ?? $0 }
        let more = lines.count > 4 ? " …" : ""

        return (.warn, "\(lines.count) outdated: \(names.joined(separator: ", "))\(more)")
    }

    public static func commandLineTools(_ text: String) -> (CheckStatus, String) {
        text.hasPrefix("/")
            ? (.ok, text.trimmingCharacters(in: .whitespacesAndNewlines)) : (.warn, "Not installed")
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

    public static func extensionsWaitingForRestart(_ text: String) -> [String] {
        text.split(separator: "\n")
            .filter { $0.contains("waiting to uninstall on reboot") }
            .compactMap { line in
                // The name is the third-last field in the tab-separated line.
                let fields = line.split(separator: "\t").map(String.init).filter { !$0.isEmpty }

                return fields.count >= 3 ? fields[fields.count - 2] : nil
            }
    }

    public static func pendingRemovals(_ text: String) -> (CheckStatus, String) {
        let names = extensionsWaitingForRestart(text)

        switch names.count {
        case 0:
            return (.ok, "Nothing waits for a restart")
        case 1:
            return (.warn, "\(names[0]) waits for a restart")
        default:
            return (.warn, "\(names.count) extensions wait for a restart")
        }
    }

    /// The command that thins every local snapshot, since it asks for more space than any disk has
    /// at the most urgent level.
    public static let thinSnapshotsCommand = "/usr/bin/tmutil thinlocalsnapshots / 9999999999999 4"

    /// Reads the date in each snapshot name such as `com.apple.TimeMachine.2026-12-01-123456.local`.
    public static func snapshotDates(_ text: String) -> [Date] {
        let format = Date.ISO8601FormatStyle().year().month().day()

        return text.split(separator: "\n").compactMap { line in
            guard line.hasPrefix("com.apple.") else {
                return nil
            }

            let parts = line.split(separator: ".")

            return parts.compactMap { try? Date(String($0.prefix(10)), strategy: format) }.first
        }
    }

    public static func snapshots(_ text: String, now: Date = Date()) -> (CheckStatus, String) {
        guard text.contains("Snapshots for disk") else {
            return (.skipped, "Not available")
        }

        let count = text.split(separator: "\n").filter { $0.hasPrefix("com.apple.") }.count

        guard count > 0 else {
            return (.ok, "None")
        }

        // The snapshot name holds only a date, so two days is the first age that cannot be today's.
        let days = snapshotDates(text).min().map { Int(now.timeIntervalSince($0)) / 86_400 }

        if let days, days >= 2 {
            return (.warn, "\(count) held, the oldest from \(counted(days, "day")) ago")
        }

        return (.ok, "\(count) held. macOS frees them when it needs space")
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
            days == 0 ? "Restarted today" : "\(counted(days, "day")) since last restart"

        return (days > 14 ? .warn : .ok, summary)
    }

}
