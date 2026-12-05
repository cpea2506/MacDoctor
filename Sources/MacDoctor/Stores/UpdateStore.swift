import AppKit
import MacDoctorCore
import Observation

/// Whether a newer MacDoctor has been published on GitHub. It asks GitHub's releases API, which is
/// the only request the app makes by itself, and it never installs anything: downloading opens the
/// release page.
@Observable
@MainActor
final class UpdateStore {
    enum State: Equatable {
        case idle
        case checking
        case upToDate
        case available(AppRelease)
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

    /// The release to announce in the banner: newer than this one and not dismissed.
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

    /// A check the user asked for also ends in an alert. An automatic one only updates the state.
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

    func download(_ release: AppRelease) {
        NSWorkspace.shared.open(release.pageURL)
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
        }
        catch {
            return .failed(error.localizedDescription)
        }
    }
}
