import Foundation

/// A published release of MacDoctor on GitHub.
public struct AppRelease: Equatable, Sendable {
    /// The version without the leading "v", such as "0.3.0".
    public let version: String
    /// The release page, which has the notes and the download.
    public let pageURL: URL
    public let notes: String
    /// The zip attached to the release, which is nil when the release has none to install.
    public let zipURL: URL?

    public init(version: String, pageURL: URL, notes: String, zipURL: URL? = nil) {
        self.version = version
        self.pageURL = pageURL
        self.notes = notes
        self.zipURL = zipURL
    }
}

/// The update check for MacDoctor. Parsing and version comparison live here so tests can reach
/// them, and the app makes the request itself.
public enum AppUpdate {
    public static let repository = "cpea2506/MacDoctor"

    /// GitHub's "latest release" address, which skips drafts and pre-releases.
    public static var latestReleaseURL: URL {
        URL(string: "https://api.github.com/repos/\(repository)/releases/latest")!
    }

    private struct Payload: Decodable {
        let tag: String
        let page: URL
        let body: String?
        let draft: Bool?
        let prerelease: Bool?
        let assets: [Asset]?

        struct Asset: Decodable {
            let name: String
            let url: URL

            private enum CodingKeys: String, CodingKey {
                case name
                case url = "browser_download_url"
            }
        }

        private enum CodingKeys: String, CodingKey {
            case tag = "tag_name"
            case page = "html_url"
            case body
            case draft
            case prerelease
            case assets
        }
    }

    /// Returns nil for a draft, a pre-release or a tag with no version, so only a real release is
    /// offered.
    public static func release(fromJSON data: Data) -> AppRelease? {
        guard let payload = try? JSONDecoder().decode(Payload.self, from: data),
            payload.draft != true, payload.prerelease != true
        else {
            return nil
        }

        let version =
            payload.tag.hasPrefix("v") ? String(payload.tag.dropFirst()) : payload.tag
        guard numbers(in: version) != nil else {
            return nil
        }

        return AppRelease(
            version: version,
            pageURL: payload.page,
            notes: payload.body ?? "",
            zipURL: payload.assets?.first {
                $0.name.hasSuffix(".zip") && $0.url.scheme == "https"
            }?.url
        )
    }

    /// Compares the parts as numbers because "0.10.0" is newer than "0.9.0", and counts a missing
    /// part as zero so "1.0" equals "1.0.0".
    public static func isNewer(_ candidate: String, than current: String) -> Bool {
        guard let new = numbers(in: candidate), let old = numbers(in: current) else {
            return false
        }

        let length = max(new.count, old.count)
        func padded(_ parts: [Int]) -> [Int] {
            parts + Array(repeating: 0, count: length - parts.count)
        }
        for (newPart, oldPart) in zip(padded(new), padded(old)) where newPart != oldPart {
            return newPart > oldPart
        }

        return false
    }

    private static func numbers(in version: String) -> [Int]? {
        let parts = version.split(separator: ".", omittingEmptySubsequences: false).map {
            Int($0)
        }

        return parts.contains(nil) || parts.isEmpty ? nil : parts.compactMap { $0 }
    }
}
