import AppKit
import MacDoctorCore

/// The privacy permissions (Full Disk Access, Accessibility, …) and which of their apps are gone.
extension SystemModel {
    static let systemTCCPath = "/Library/Application Support/com.apple.TCC/TCC.db"

    /// Services that have at least one entry, in a stable order.
    var permissionServices: [String] {
        PermissionServices.sorted(Array(Set(permissions.map(\.entry.service))))
    }

    func notFoundCount(for service: String) -> Int {
        permissions.filter { $0.entry.service == service && $0.status == .notFound }.count
    }

    /// Reads the system database (and the user's, if present) and checks each app is still installed.
    func loadPermissions() async {
        isLoadingPermissions = true
        defer { isLoadingPermissions = false }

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
        let found = await lookUpInstalled(ids)

        permissions = entries.map { entry in
            let status = PermissionAudit.status(
                for: entry, foundByLaunchServices: found.paths[entry.client] != nil,
                foundBySpotlight: found.spotlight.contains(entry.client))
            return PermissionRow(entry: entry, status: status, appPath: found.paths[entry.client])
        }
        permissionsAccessDenied = denied && entries.isEmpty
    }

    /// Finds installed apps by bundle identifier with two independent lookups: LaunchServices first,
    /// then Spotlight for whatever it missed. Used wherever "is this app still here?" matters.
    func lookUpInstalled(_ ids: Set<String>) async -> (
        paths: [String: String], spotlight: Set<String>
    ) {
        var paths: [String: String] = [:]
        for id in ids {
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
                paths[id] = url.path
            }
        }
        return (paths, await spotlightFound(ids.filter { paths[$0] == nil }))
    }

    /// One `mdfind` for all the identifiers LaunchServices missed, mapped back through each app's Info.plist.
    private func spotlightFound(_ ids: [String]) async -> Set<String> {
        guard !ids.isEmpty else {
            return []
        }
        let output = await CommandRunner.run(
            "/usr/bin/mdfind", [PermissionAudit.spotlightQuery(ids: ids)], timeout: 30)
        var found: Set<String> = []
        for line in output.split(separator: "\n") {
            if let id = Bundle(path: String(line))?.bundleIdentifier {
                found.insert(id)
            }
        }
        return found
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
    func removeStalePermissions(service: String) async {
        let targets = permissions.filter {
            $0.entry.service == service && $0.status == .notFound
                && StubBundle.isSafeBundleID($0.entry.client)
        }
        guard !targets.isEmpty else {
            return
        }
        isRemovingPermissions = true
        permissionsMessage = nil
        defer { isRemovingPermissions = false }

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
        await loadPermissions()
        let remaining = notFoundCount(for: service)
        let removed = targets.count - remaining
        let done = RemovalWording(
            .remove,
            subject: RemovalWording.subject(count: removed, singular: "entry", plural: "entries")
        ).done
        permissionsMessage =
            removed == 0
            ? "macOS did not remove them. Use System Settings instead."
            : remaining == 0
                ? done : "\(done) \(remaining) could not be removed. Use System Settings for those."
    }
}
