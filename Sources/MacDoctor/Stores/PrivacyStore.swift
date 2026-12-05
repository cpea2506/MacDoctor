import AppKit
import MacDoctorCore
import Observation

/// The privacy permissions (Full Disk Access, Accessibility, …) and which of their apps are gone,
/// plus whether MacDoctor itself has Full Disk Access.
@Observable
@MainActor
final class PrivacyStore {
    /// Permissions from the TCC database, and whether MacDoctor was allowed to read it.
    var permissions: [PermissionRow] = []
    var accessDenied = false
    var isRemoving = false
    var message: String?
    var isLoading = false
    var hasFullDiskAccess = false

    static let systemTCCPath = "/Library/Application Support/com.apple.TCC/TCC.db"

    /// Services that have at least one entry, in a stable order.
    var services: [String] {
        PermissionServices.sorted(Array(Set(permissions.map(\.entry.service))))
    }

    /// Missing apps whose entries `tccutil` can reset. Entries it cannot address, such as ones named
    /// by a file path, can only be removed in System Settings.
    func removable(for service: String) -> [PermissionRow] {
        permissions.filter {
            $0.entry.service == service && $0.status == .notFound
                && StubBundle.isSafeTCCClient($0.entry.client)
        }
    }

    func notFoundCount(for service: String) -> Int {
        permissions.filter { $0.entry.service == service && $0.status == .notFound }.count
    }

    /// Reads the system database (and the user's, if present) and checks each app is still installed.
    func load() async {
        guard !isLoading else {
            return
        }
        isLoading = true
        defer { isLoading = false }

        let paths = [
            Self.systemTCCPath,
            NSHomeDirectory() + "/Library/Application Support/com.apple.TCC/TCC.db",
        ]
        .filter { FileManager.default.fileExists(atPath: $0) }
        var entries: [PermissionEntry] = []
        var seen: Set<String> = []
        var denied = false
        for path in paths {
            let run = await CommandRunner.runChecked(
                "/usr/bin/sqlite3",
                [
                    "-readonly", "-json", path,
                    "select service, client, client_type, auth_value, last_modified from access",
                ],
                timeout: 20
            )
            let parsed = PermissionParser.entries(fromJSON: run.output)
            if parsed.isEmpty,
                run.output.contains("unable to open")
                    || run.output.contains("authorization denied")
            {
                denied = true
            }
            for var entry in parsed where seen.insert(entry.id).inserted {
                entry.isSystemWide = path == Self.systemTCCPath
                entries.append(entry)
            }
        }

        let ids = Set(
            entries.filter { $0.clientType == 0 && !$0.client.hasPrefix("com.apple.") }
                .map(
                    \.client
                )
        )
        let found = await InstalledApps.lookUp(ids)

        permissions = entries.map { entry in
            let status = PermissionAudit.status(
                for: entry,
                foundByLaunchServices: found.paths[entry.client] != nil,
                foundBySpotlight: found.spotlight.contains(entry.client)
            )
            return PermissionRow(
                entry: entry,
                status: status,
                appPath: found.paths[entry.client]
            )
        }
        accessDenied = denied && entries.isEmpty
    }

    /// Opens the matching Privacy & Security pane, where the − button removes an entry.
    func openPrivacySettings(for service: String) {
        let anchors = [
            "kTCCServiceSystemPolicyAllFiles": "?Privacy_AllFiles",
            "kTCCServiceAccessibility": "?Privacy_Accessibility",
            "kTCCServiceScreenCapture": "?Privacy_ScreenCapture",
            "kTCCServiceListenEvent": "?Privacy_ListenEvent",
        ]
        let base =
            "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension"
        if let url = URL(string: base + (anchors[service] ?? "")) {
            NSWorkspace.shared.open(url)
        }
    }

    private static let lsregister =
        "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

    /// Resets the permission for every app of this service that cannot be found. `tccutil` refuses an
    /// identifier macOS no longer knows, so each one gets a stand-in app registered for a moment,
    /// and is unregistered and deleted straight after. Nothing for installed apps is touched.
    func removeStale(service: String) async {
        let targets = removable(for: service)
        guard !targets.isEmpty else {
            message =
                "macOS only lets System Settings remove these. Use Open in System Settings."
            return
        }
        isRemoving = true
        message = nil
        defer { isRemoving = false }

        let stubs = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Caches/MacDoctorStubs")
        let tccName = StubBundle.tccutilService(for: service)
        for row in targets where !row.entry.isSystemWide {
            await resetWithStandIn(
                bundleID: row.entry.client,
                tccName: tccName,
                in: stubs
            )
        }
        // Entries in the system-wide list can only be changed as root: one password prompt.
        let systemWide = targets.filter(\.entry.isSystemWide)
        let outcome = await resetSystemWide(systemWide, in: stubs)
        try? FileManager.default.removeItem(at: stubs)

        // Trust the database, not the command output: re-read it and count what is really gone.
        await load()
        let remaining = notFoundCount(for: service)
        switch outcome {
        case .cancelled:
            message =
                "Cancelled. \(counted(remaining, "entry")) still need your password."
        case .failed(let reason):
            message = RemovalWording(
                .remove,
                subject: RemovalWording.subject(
                    count: systemWide.count,
                    singular: "entry",
                    plural: "entries"
                )
            )
            .failure(reason)
        case .success:
            message = Self.resultMessage(
                removed: targets.count - remaining,
                remaining: remaining
            )
        }
    }

    /// Resets the system-wide entries behind the administrator prompt. Nothing to do is a success.
    private func resetSystemWide(
        _ rows: [PermissionRow],
        in folder: URL
    ) async
        -> AdminScript.Outcome
    {
        var resets: [(service: String, bundleID: String, stub: String)] = []
        for row in rows {
            let stub = folder.appendingPathComponent("\(UUID().uuidString).app")
            if (try? Self.writeStandIn(at: stub, bundleID: row.entry.client)) != nil {
                resets.append((row.entry.service, row.entry.client, stub.path))
            }
        }
        guard
            let command = StubBundle.adminResetCommand(
                resets: resets,
                lsregister: Self.lsregister
            )
        else {
            return .success
        }
        return await AdminScript.run(
            command,
            prompt:
                "MacDoctor wants to reset \(counted(resets.count, "permission")) of apps that are no longer installed."
        )
    }

    /// Registers a stand-in app for `bundleID`, resets its permission, and removes the stand-in.
    private func resetWithStandIn(bundleID: String, tccName: String, in folder: URL) async
    {
        let stub = folder.appendingPathComponent("\(UUID().uuidString).app")
        defer { try? FileManager.default.removeItem(at: stub) }
        do {
            try Self.writeStandIn(at: stub, bundleID: bundleID)
        }
        catch {
            return
        }
        _ = await CommandRunner.run(Self.lsregister, ["-f", stub.path], timeout: 20)
        _ = await CommandRunner.run(
            "/usr/bin/tccutil",
            ["reset", tccName, bundleID],
            timeout: 20
        )
        _ = await CommandRunner.run(Self.lsregister, ["-u", stub.path], timeout: 20)
    }

    /// The smallest app bundle LaunchServices will register: an Info.plist and an empty program.
    private static func writeStandIn(at stub: URL, bundleID: String) throws {
        let fileManager = FileManager.default
        let programFolder = stub.appendingPathComponent("Contents/MacOS")
        try fileManager.createDirectory(
            at: programFolder,
            withIntermediateDirectories: true
        )
        try StubBundle.infoPlist(bundleID: bundleID)
            .write(
                to: stub.appendingPathComponent("Contents/Info.plist"),
                atomically: true,
                encoding: .utf8
            )
        let program = programFolder.appendingPathComponent("stub")
        try "#!/bin/sh\nexit 0\n".write(to: program, atomically: true, encoding: .utf8)
        try fileManager.setAttributes(
            [.posixPermissions: 0o755],
            ofItemAtPath: program.path
        )
    }

    private static func resultMessage(removed: Int, remaining: Int) -> String {
        let done = RemovalWording(
            .remove,
            subject: RemovalWording.subject(
                count: removed,
                singular: "entry",
                plural: "entries"
            )
        )
        .done
        switch (removed, remaining) {
        case (0, _):
            return "macOS did not remove them. Use System Settings instead."
        case (_, 0):
            return done
        default:
            return
                "\(done) \(remaining) could not be removed. Use System Settings for those."
        }
    }

    /// TCC protects its own database, so actually opening it proves Full Disk Access. The system
    /// copy exists on every Mac; the per-user copy is often absent. `isReadableFile` would not do:
    /// the file is mode 644, so it says yes even without access.
    func checkFullDiskAccess() {
        let fd = open(Self.systemTCCPath, O_RDONLY)
        let granted = fd >= 0
        if granted {
            close(fd)
        }
        // Only write on change: this runs on every re-focus and a redundant write re-renders every screen.
        if granted != hasFullDiskAccess {
            hasFullDiskAccess = granted
        }
    }

    func requestFullDiskAccess() {
        // The pre-Ventura `com.apple.preference.security` pane no longer deep-links.
        let url = URL(
            string:
                "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_AllFiles"
        )
        guard let url else {
            return
        }
        NSWorkspace.shared.open(url)
    }
}
