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

    func notFoundCount(for service: String) -> Int {
        permissions.filter { $0.entry.service == service && $0.status == .notFound }.count
    }

    /// Reads the system database (and the user's, if present) and checks each app is still installed.
    func load() async {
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
                ], timeout: 20)
            let parsed = PermissionParser.entries(fromJSON: run.output)
            if parsed.isEmpty,
                run.output.contains("unable to open") || run.output.contains("authorization denied")
            {
                denied = true
            }
            for entry in parsed where seen.insert(entry.id).inserted {
                entries.append(entry)
            }
        }

        let ids = Set(
            entries.filter { $0.clientType == 0 && !$0.client.hasPrefix("com.apple.") }.map(
                \.client))
        let found = await InstalledApps.lookUp(ids)

        permissions = entries.map { entry in
            let status = PermissionAudit.status(
                for: entry, foundByLaunchServices: found.paths[entry.client] != nil,
                foundBySpotlight: found.spotlight.contains(entry.client))
            return PermissionRow(entry: entry, status: status, appPath: found.paths[entry.client])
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
        let base = "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension"
        if let url = URL(string: base + (anchors[service] ?? "")) {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Removal

    private static let lsregister =
        "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

    /// Resets the permission for every app of this service that cannot be found. `tccutil` refuses an
    /// identifier macOS no longer knows, so each one gets a stand-in app registered for a moment,
    /// and is unregistered and deleted straight after. Nothing for installed apps is touched.
    func removeStale(service: String) async {
        let targets = permissions.filter {
            $0.entry.service == service && $0.status == .notFound
                && StubBundle.isSafeBundleID($0.entry.client)
        }
        guard !targets.isEmpty else {
            return
        }
        isRemoving = true
        message = nil
        defer { isRemoving = false }

        let name = StubBundle.tccutilService(for: service)
        let folder = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Caches/MacDoctorStubs")
        for row in targets {
            let id = row.entry.client
            let stub = folder.appendingPathComponent("\(id).app")
            defer { try? FileManager.default.removeItem(at: stub) }
            do {
                let macOS = stub.appendingPathComponent("Contents/MacOS")
                try FileManager.default.createDirectory(
                    at: macOS, withIntermediateDirectories: true)
                try StubBundle.infoPlist(bundleID: id).write(
                    to: stub.appendingPathComponent("Contents/Info.plist"), atomically: true,
                    encoding: .utf8)
                let executable = macOS.appendingPathComponent("stub")
                try "#!/bin/sh\nexit 0\n".write(to: executable, atomically: true, encoding: .utf8)
                try FileManager.default.setAttributes(
                    [.posixPermissions: 0o755], ofItemAtPath: executable.path)
            } catch {
                continue
            }
            _ = await CommandRunner.run(Self.lsregister, ["-f", stub.path], timeout: 20)
            _ = await CommandRunner.run("/usr/bin/tccutil", ["reset", name, id], timeout: 20)
            _ = await CommandRunner.run(Self.lsregister, ["-u", stub.path], timeout: 20)
        }
        try? FileManager.default.removeItem(at: folder)

        // Trust the database, not the command output: re-read it and count what is really gone.
        await load()
        let remaining = notFoundCount(for: service)
        let removed = targets.count - remaining
        let done = RemovalWording(
            .remove,
            subject: RemovalWording.subject(count: removed, singular: "entry", plural: "entries")
        ).done
        message =
            removed == 0
            ? "macOS did not remove them. Use System Settings instead."
            : remaining == 0
                ? done : "\(done) \(remaining) could not be removed. Use System Settings for those."
    }

    // MARK: - Full Disk Access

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
