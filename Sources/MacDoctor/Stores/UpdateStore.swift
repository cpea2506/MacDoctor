import AppKit
import CryptoKit
import MacDoctorCore
import Observation

/// Whether a newer MacDoctor is on GitHub, and installing it over the running app. The release
/// and its download are the app's only network calls.
@Observable
@MainActor
final class UpdateStore {
    enum State: Equatable {
        case idle
        case checking
        case upToDate
        case available(AppRelease)
        case installing
        case failed(String)
    }

    /// What a check the user asked for found, shown once in an alert.
    struct Answer: Identifiable {
        let id = UUID()
        let title: String
        let message: String
        let release: AppRelease?
    }

    var state: State = .idle
    var answer: Answer?
    private(set) var dismissedVersion = UserDefaults.standard.string(
        forKey: "dismissedUpdate"
    )

    let currentVersion =
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        ?? "0"

    /// The release to announce in the banner, which is newer than this one and not dismissed.
    var announced: AppRelease? {
        if case .available(let release) = state, release.version != dismissedVersion {
            return release
        }

        return nil
    }

    /// Checks at most once a day, and only when the user has not turned it off in Settings.
    func checkAutomaticallyIfDue() async {
        let enabled =
            UserDefaults.standard.object(forKey: "checkForUpdates") as? Bool ?? true
        let last = UserDefaults.standard.double(forKey: "lastUpdateCheck")
        guard enabled, Date().timeIntervalSince1970 - last > 86_400 else {
            return
        }

        await check(userInitiated: false)
    }

    /// Ends a check the user asked for in an alert, while an automatic one only updates the state.
    func check(userInitiated: Bool) async {
        guard state != .checking else {
            return
        }

        state = .checking
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "lastUpdateCheck")

        state = await fetchState()
        guard userInitiated else {
            return
        }

        switch state {
        case .available(let release):
            answer = Answer(
                title: "MacDoctor \(release.version) is available",
                message: "You have \(currentVersion).",
                release: release
            )
        case .failed(let reason):
            answer = Answer(
                title: "Could not check for updates",
                message: reason,
                release: nil
            )
        default:
            answer = Answer(
                title: "MacDoctor is up to date",
                message: "You have version \(currentVersion).",
                release: nil
            )
        }
    }

    /// Falls back to the release page when the app's folder is not writable, such as an app run
    /// from a disk image, or the release has no zip.
    func install(_ release: AppRelease) async {
        let app = Bundle.main.bundleURL
        guard let zip = release.zipURL,
            FileManager.default.isWritableFile(atPath: app.deletingLastPathComponent().path)
        else {
            NSWorkspace.shared.open(release.pageURL)

            return
        }

        state = .installing

        do {
            let fresh = try await download(zip)
            try swap(in: app, with: fresh)
            NSApp.terminate(nil)
        } catch {
            state = .failed(error.localizedDescription)
            answer = Answer(
                title: "Could not install the update", message: error.localizedDescription,
                release: nil)
        }
    }

    /// Hashes in chunks off the main actor so a large zip neither fills memory nor freezes the UI.
    nonisolated private static func sha256(of file: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }

        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty {
            hasher.update(data: chunk)
        }

        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// Returns the unpacked app after checking the zip against the release's checksum file and the
    /// app against this one's identity, so a damaged or wrong download is never installed.
    private func download(_ zip: URL) async throws -> URL {
        let (file, _) = try await URLSession.shared.download(from: zip)
        let (sum, _) = try await URLSession.shared.data(
            from: zip.appendingPathExtension("sha256"))
        let expected = String(decoding: sum, as: UTF8.self).split(separator: " ").first
        let actual = try await Task.detached { try Self.sha256(of: file) }.value
        guard expected.map(String.init) == actual else {
            throw UpdateError("The download did not match its checksum.")
        }

        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("MacDoctorUpdate-\(UUID().uuidString)")
        let unpacked = await CommandRunner.runChecked(
            "/usr/bin/ditto", ["-x", "-k", file.path, folder.path], timeout: 60)
        let fresh = folder.appendingPathComponent(Bundle.main.bundleURL.lastPathComponent)
        let verified = await CommandRunner.runChecked(
            "/usr/bin/codesign", ["--verify", "--deep", "--strict", fresh.path], timeout: 30)
        guard unpacked.exitStatus == 0, verified.exitStatus == 0,
            Bundle(url: fresh)?.bundleIdentifier == Bundle.main.bundleIdentifier
        else {
            throw UpdateError("The downloaded app could not be verified.")
        }

        return fresh
    }

    /// Hands the replacement to a shell that outlives the app, since the running bundle cannot be
    /// replaced from inside. The old copy is put back if the new one fails to move in.
    private func swap(in app: URL, with fresh: URL) throws {
        let script = """
            while kill -0 "$1" 2>/dev/null; do sleep 0.2; done
            old="$3.old"
            rm -rf "$old"
            mv "$3" "$old" && ditto "$2" "$3" && rm -rf "$old" || { rm -rf "$3"; mv "$old" "$3"; }
            open "$3"
            """
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = [
            "-c", script, "sh", String(ProcessInfo.processInfo.processIdentifier), fresh.path,
            app.path,
        ]
        try process.run()
    }

    private struct UpdateError: LocalizedError {
        let errorDescription: String?

        init(_ message: String) {
            errorDescription = message
        }
    }

    /// Hides the banner for this version. A newer release shows it again.
    func dismiss(_ release: AppRelease) {
        dismissedVersion = release.version
        UserDefaults.standard.set(release.version, forKey: "dismissedUpdate")
    }

    private func fetchState() async -> State {
        var request = URLRequest(
            url: AppUpdate.latestReleaseURL,
            cachePolicy: .reloadIgnoringLocalCacheData,
            timeoutInterval: 15
        )
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("MacDoctor", forHTTPHeaderField: "User-Agent")
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0

            switch status {
            case 200:
                if let release = AppUpdate.release(fromJSON: data),
                    AppUpdate.isNewer(release.version, than: currentVersion)
                {
                    return .available(release)
                }

                return .upToDate
            case 404:
                return .upToDate
            case 403, 429:
                return .failed("GitHub is limiting requests. Try again later.")
            default:
                return .failed("GitHub answered with status \(status).")
            }
        } catch {
            return .failed(error.localizedDescription)
        }
    }
}
