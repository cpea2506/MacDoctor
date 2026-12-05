import Foundation

/// A published release of MacDoctor on GitHub.
public struct AppRelease: Equatable, Sendable {
    /// The version without the leading "v", such as "0.3.0".
    public let version: String
    /// The release page, which has the notes and the download.
    public let pageURL: URL
    public let notes: String

    public init(version: String, pageURL: URL, notes: String) {
        self.version = version
        self.pageURL = pageURL
        self.notes = notes
    }
}

/// Finding out whether a newer MacDoctor exists. Reading GitHub's answer and comparing versions are
/// here, where tests can reach them; the request itself is made by the app.
public enum AppUpdate {
    public static let repository = "cpea2506/MacDoctor"

    /// GitHub's "latest release": the newest one that is published and not a pre-release.
    public static var latestReleaseURL: URL {
        URL(string: "https://api.github.com/repos/\(repository)/releases/latest")!
    }

    private struct Payload: Decodable {
        let tag: String
        let page: URL
        let body: String?
        let draft: Bool?
        let prerelease: Bool?

        private enum CodingKeys: String, CodingKey {
            case tag = "tag_name"
            case page = "html_url"
            case body
            case draft
            case prerelease
        }
    }

    /// The release in GitHub's JSON, or nil when it is a draft, a pre-release or has no version
    /// in its tag.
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
            notes: payload.body ?? ""
        )
    }

    /// True when `candidate` is a higher version than `current`. "0.10.0" is newer than "0.9.0",
    /// and a missing part counts as zero, so "1.0" equals "1.0.0".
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

    /// The numeric parts of a version, or nil if any part is not a number.
    private static func numbers(in version: String) -> [Int]? {
        let parts = version.split(separator: ".", omittingEmptySubsequences: false).map {
            Int($0)
        }

        return parts.contains(nil) || parts.isEmpty ? nil : parts.compactMap { $0 }
    }
}
