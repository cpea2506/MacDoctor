import Foundation

public enum AppSource: String, Sendable {
    case builtIn = "Built-in"
    case appStore = "App Store"
    case homebrew = "Homebrew"
    case other = "Other"
}

public enum AppArch: String, Sendable {
    case native = "Apple Silicon"
    case intel = "Intel"
    case unknown = "—"
}

public struct AppInfo: Identifiable, Sendable {
    public var id: String { path }
    public let name: String
    public let path: String
    public let version: String
    public let source: AppSource
    public let arch: AppArch
    public let bytes: Int64
    public let lastUsed: Date?

    public init(
        name: String, path: String, version: String, source: AppSource, arch: AppArch, bytes: Int64,
        lastUsed: Date?
    ) {
        self.name = name
        self.path = path
        self.version = version
        self.source = source
        self.arch = arch
        self.bytes = bytes
        self.lastUsed = lastUsed
    }

    // Plain Comparable values so the table can sort by column.
    public var lastUsedSort: Date { lastUsed ?? .distantPast }
    public var sourceName: String { source.rawValue }
    public var archName: String { arch.rawValue }

    /// Third-party app nobody opened for `days` days (or ever, as far as Spotlight knows).
    public func isUnused(days: Int = 90, now: Date = Date()) -> Bool {
        guard source != .builtIn else { return false }
        guard let lastUsed else { return true }
        return now.timeIntervalSince(lastUsed) > Double(days) * 86_400
    }
}

public enum AppScanner {
    // MARK: Parsers (pure, tested)

    /// Reads the output of `file -b <executable>`. Universal binaries with an arm64 slice count as native.
    public static func architecture(fromFileOutput text: String) -> AppArch {
        if text.contains("arm64") { return .native }
        return text.contains("x86_64") ? .intel : .unknown
    }

    /// Reads `mdls -name kMDItemLastUsedDate -raw`, e.g. "2026-11-30 10:00:00 +0000" or "(null)".
    public static func lastUsed(fromMdls text: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss Z"
        return formatter.date(from: text.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    // MARK: Scanning

    public static func scan() async -> [AppInfo] {
        let home = NSHomeDirectory()
        let roots = [
            "/Applications", "/Applications/Utilities", "/System/Applications",
            "/System/Applications/Utilities",
            "\(home)/Applications",
        ]
        let urls = roots.flatMap { root -> [URL] in
            let names = (try? FileManager.default.contentsOfDirectory(atPath: root)) ?? []
            return names.filter { $0.hasSuffix(".app") }.map {
                URL(fileURLWithPath: "\(root)/\($0)")
            }
        }
        let casks = caskApps()
        var apps: [AppInfo] = []
        // At most 8 apps in flight: each one spawns a couple of processes.
        await withTaskGroup(of: AppInfo.self) { group in
            var iterator = urls.makeIterator()
            for _ in 0..<8 {
                if let url = iterator.next() {
                    group.addTask { await info(for: url, casks: casks) }
                }
            }
            for await app in group {
                apps.append(app)
                if let url = iterator.next() {
                    group.addTask { await info(for: url, casks: casks) }
                }
            }
        }
        return apps.sorted { $0.bytes > $1.bytes }
    }

    /// File names of apps installed by Homebrew casks (Caskroom/<token>/<version>/<App>.app).
    static func caskApps() -> Set<String> {
        let fileManager = FileManager.default
        var names: Set<String> = []
        for root in ["/opt/homebrew/Caskroom", "/usr/local/Caskroom"] {
            for token in (try? fileManager.contentsOfDirectory(atPath: root)) ?? [] {
                for version in (try? fileManager.contentsOfDirectory(atPath: "\(root)/\(token)"))
                    ?? []
                {
                    let files =
                        (try? fileManager.contentsOfDirectory(atPath: "\(root)/\(token)/\(version)"))
                        ?? []
                    names.formUnion(files.filter { $0.hasSuffix(".app") })
                }
            }
        }
        return names
    }

    static func info(for url: URL, casks: Set<String>) async -> AppInfo {
        let plist =
            NSDictionary(contentsOf: url.appendingPathComponent("Contents/Info.plist"))
            as? [String: Any] ?? [:]
        let name =
            plist["CFBundleDisplayName"] as? String ?? plist["CFBundleName"] as? String
            ?? url.deletingPathExtension().lastPathComponent
        let executable = (plist["CFBundleExecutable"] as? String).map {
            url.path + "/Contents/MacOS/" + $0
        }
        let source: AppSource =
            url.path.hasPrefix("/System/")
            ? .builtIn
            : FileManager.default.fileExists(atPath: url.path + "/Contents/_MASReceipt")
                ? .appStore : casks.contains(url.lastPathComponent) ? .homebrew : .other

        async let fileOut = CommandRunner.run("/usr/bin/file", ["-b", executable ?? ""])
        async let mdlsOut = CommandRunner.run(
            "/usr/bin/mdls", ["-name", "kMDItemLastUsedDate", "-raw", url.path])
        let bytes = await Task.detached(priority: .utility) { allocatedSize(of: url) }.value

        return AppInfo(
            name: name, path: url.path,
            version: plist["CFBundleShortVersionString"] as? String ?? "—",
            source: source, arch: architecture(fromFileOutput: await fileOut), bytes: bytes,
            lastUsed: lastUsed(fromMdls: await mdlsOut))
    }

    static func allocatedSize(of url: URL) -> Int64 {
        let keys: [URLResourceKey] = [.totalFileAllocatedSizeKey]
        let files = FileManager.default.enumerator(at: url, includingPropertiesForKeys: keys)
        var total: Int64 = 0
        while let file = files?.nextObject() as? URL {
            total += Int64(
                (try? file.resourceValues(forKeys: Set(keys)).totalFileAllocatedSize) ?? 0)
        }
        return total
    }
}
