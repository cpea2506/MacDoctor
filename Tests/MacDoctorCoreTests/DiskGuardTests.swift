import MacDoctorCore
import Testing

struct DiskGuardTests {
    private let home = "/Users/me"

    @Test func offersThingsInsideHomeFolders() {
        #expect(DiskGuard.canTrash("/Users/me/Movies/big.mov", home: home))
        #expect(DiskGuard.canTrash("/Users/me/Library/Caches/com.x.app", home: home))
    }

    @Test func protectsPlacesAndAnythingOutsideHome() {
        #expect(!DiskGuard.canTrash("/Users/me", home: home))
        #expect(!DiskGuard.canTrash("/Users/me/Documents", home: home))
        #expect(!DiskGuard.canTrash("/Users/me/Library", home: home))
        #expect(!DiskGuard.canTrash("/Users/me/Library/Caches", home: home))
        #expect(!DiskGuard.canTrash("/Users/other/Movies/big.mov", home: home))
        #expect(!DiskGuard.canTrash("/Users/me/../other/x/y", home: home))
        #expect(!DiskGuard.canTrash("/Applications/Safari.app", home: home))
    }
}
