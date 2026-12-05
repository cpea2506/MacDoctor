import MacDoctorCore
import Testing

struct HomebrewCleanupTests {
    @Test func listsTheFormulaeAutoremoveWouldTake() {
        let text = """
            ==> Would autoremove 2 unneeded formulae:
            libexample
            tool-helper
            ==> Another heading
            not-a-formula here
            """
        #expect(
            HomebrewCleanup.unneededFormulae(fromDryRun: text) == ["libexample", "tool-helper"])
        #expect(HomebrewCleanup.unneededFormulae(fromDryRun: "").isEmpty)
    }

    @Test func readsTheSizeCleanupWouldFree() {
        let text = """
            Would remove: /opt/example/old (3 files, 1.2GB)
            ==> This operation would free approximately 1.5GB of disk space.
            """
        #expect(HomebrewCleanup.freeableBytes(fromDryRun: text) == 1_610_612_736)
        #expect(
            HomebrewCleanup.freeableBytes(
                fromDryRun: "==> This operation would free approximately 512.5MB of disk space.")
                == 537_395_200)
        #expect(HomebrewCleanup.freeableBytes(fromDryRun: "") == 0)
    }
}
