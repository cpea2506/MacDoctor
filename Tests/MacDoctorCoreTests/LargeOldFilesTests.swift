import Foundation
import MacDoctorCore
import Testing

struct LargeOldFilesTests {
    private let home = "/Users/example"

    @Test func offersOrdinaryFilesInTheHomeFolder() {
        #expect(!LargeOldFiles.shouldSkip("/Users/example/Movies/clip.mov", home: home))
        #expect(!LargeOldFiles.shouldSkip("/Users/example/Projects/a/b.iso", home: home))
    }

    @Test func skipsOtherPlacesAndPagesThatOwnThem() {
        for path in [
            "/Applications/Big.dmg", "/Users/example/Library/Caches/x.bin",
            "/Users/example/Downloads/x.dmg", "/Users/example/.docker/x.raw",
            "/Users/example/Pictures/Photos.photoslibrary/o/x.heic",
            "/Users/example/Projects/a/node_modules/x/y.node", "/Users/example",
            "/Users/example2/x.bin",
        ] {
            #expect(LargeOldFiles.shouldSkip(path, home: home), "\(path)")
        }
    }

    @Test func usesTheNewestDateForAge() {
        let now = Date(timeIntervalSince1970: 100 * 86_400 * 10)
        let old = now.addingTimeInterval(-400 * 86_400)
        let recent = now.addingTimeInterval(-10 * 86_400)
        #expect(LargeOldFiles.isOld(dates: [old, nil], now: now))
        #expect(!LargeOldFiles.isOld(dates: [old, recent], now: now))
        #expect(!LargeOldFiles.isOld(dates: [nil], now: now))
    }
}
