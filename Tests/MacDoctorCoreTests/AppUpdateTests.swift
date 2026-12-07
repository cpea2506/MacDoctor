import Foundation
import MacDoctorCore
import Testing

struct AppUpdateTests {
    @Test func comparesVersionsNumerically() {
        #expect(AppUpdate.isNewer("0.3.0", than: "0.2.0"))
        #expect(AppUpdate.isNewer("0.10.0", than: "0.9.0"))
        #expect(AppUpdate.isNewer("1.0", than: "0.9.9"))
        #expect(!AppUpdate.isNewer("0.2.0", than: "0.2.0"))
        #expect(!AppUpdate.isNewer("0.1.9", than: "0.2.0"))
        #expect(!AppUpdate.isNewer("1.0", than: "1.0.0"))
    }

    @Test func aVersionItCannotReadIsNeverNewer() {
        #expect(!AppUpdate.isNewer("nightly", than: "0.2.0"))
        #expect(!AppUpdate.isNewer("0.3.0", than: "dev"))
        #expect(!AppUpdate.isNewer("", than: "0.2.0"))
    }

    private func json(
        tag: String,
        draft: Bool = false,
        prerelease: Bool = false,
        body: String? = "Notes"
    ) -> Data {
        let body = body.map { "\"\($0)\"" } ?? "null"

        return Data(
            """
            {"tag_name":"\(tag)","html_url":"https://example.org/releases/\(tag)",
            "body":\(body),"draft":\(draft),"prerelease":\(prerelease),"assets":[]}
            """.utf8
        )
    }

    @Test func readsAReleaseAndDropsTheLeadingV() {
        let release = AppUpdate.release(fromJSON: json(tag: "v0.3.0"))
        #expect(release?.version == "0.3.0")
        #expect(release?.pageURL.absoluteString == "https://example.org/releases/v0.3.0")
        #expect(release?.notes == "Notes")
    }

    @Test func ignoresDraftsPreReleasesAndOddTags() {
        #expect(AppUpdate.release(fromJSON: json(tag: "v0.3.0", draft: true)) == nil)
        #expect(AppUpdate.release(fromJSON: json(tag: "v0.3.0", prerelease: true)) == nil)
        #expect(AppUpdate.release(fromJSON: json(tag: "nightly")) == nil)
        #expect(
            AppUpdate.release(fromJSON: Data("{\"message\":\"Not Found\"}".utf8)) == nil
        )
    }

    @Test func aReleaseWithoutNotesStillReads() {
        #expect(AppUpdate.release(fromJSON: json(tag: "v1.0.0", body: nil))?.notes == "")
    }

    @Test func picksTheZipAssetOverHttpsOnly() {
        func release(_ assets: String) -> AppRelease? {
            AppUpdate.release(
                fromJSON: Data(
                    """
                    {"tag_name":"v1.0.0","html_url":"https://example.org/r","assets":[\(assets)]}
                    """.utf8))
        }
        let sum =
            #"{"name":"A.zip.sha256","browser_download_url":"https://example.org/A.zip.sha256"}"#
        let zip = #"{"name":"A.zip","browser_download_url":"https://example.org/A.zip"}"#
        let plain = #"{"name":"A.zip","browser_download_url":"http://example.org/A.zip"}"#

        #expect(release("\(sum),\(zip)")?.zipURL?.absoluteString == "https://example.org/A.zip")
        #expect(release(plain)?.zipURL == nil)
        #expect(release("")?.zipURL == nil)
    }
}
