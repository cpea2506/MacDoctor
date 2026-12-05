import Foundation
import MacDoctorCore
import Testing

struct IgnoreListTests {
    @Test func ignoringAFolderHidesWhatIsInside() {
        var list = IgnoreList()
        list.add("/Users/me/Projects/keep")
        #expect(list.contains("/Users/me/Projects/keep"))
        #expect(list.contains("/Users/me/Projects/keep/build/out.bin"))
        #expect(!list.contains("/Users/me/Projects/keeper"))
        #expect(!list.contains("/Users/me/Projects"))
    }

    @Test func addsOnceAndRemoves() {
        var list = IgnoreList()
        list.add("/Users/me/b")
        list.add("/Users/me/a")
        list.add("/Users/me/a/../a")
        #expect(list.paths == ["/Users/me/a", "/Users/me/b"])
        list.remove("/Users/me/a")
        #expect(list.paths == ["/Users/me/b"])
    }

    @Test func seesThroughASymlink() throws {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("ignore-\(UUID().uuidString)")
        let real = base.appendingPathComponent("real")
        try FileManager.default.createDirectory(at: real, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(
            at: base.appendingPathComponent("link"), withDestinationURL: real)
        defer { try? FileManager.default.removeItem(at: base) }

        var list = IgnoreList()
        list.add(base.appendingPathComponent("link/thing").path)
        #expect(list.contains(real.appendingPathComponent("thing").path))
    }
}
