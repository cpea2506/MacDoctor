import MacDoctorCore
import Testing

struct SystemLeftoversTests {
    @Test func vendorPrefixIsTheFirstTwoLabels() {
        #expect(
            SystemLeftoverRules.vendorPrefix("com.example.driver.Disk") == "com.example"
        )
        #expect(SystemLeftoverRules.vendorPrefix("com.acme.updater") == "com.acme")
        #expect(SystemLeftoverRules.vendorPrefix("kext") == nil)
        #expect(SystemLeftoverRules.vendorPrefix("a.b") == nil)
    }

    @Test func sharingAVendorWithAnInstalledOrRunningAppMeansInUse() {
        let installed: Set<String> = ["com.acme.browser"]
        #expect(
            SystemLeftoverRules.isInUse(
                bundleID: "com.acme.updater.Agent",
                installed: installed,
                running: []
            )
        )
        #expect(
            SystemLeftoverRules.isInUse(
                bundleID: "com.example.driver.Disk",
                installed: installed,
                running: ["com.example.disk"]
            )
        )
        #expect(
            !SystemLeftoverRules.isInUse(
                bundleID: "com.example.driver.Disk",
                installed: installed,
                running: []
            )
        )
        // A name with no vendor cannot be judged, so it is treated as in use.
        #expect(
            SystemLeftoverRules.isInUse(bundleID: "mystery", installed: [], running: [])
        )
    }

    @Test func removalCommandStopsHelpersAndMovesEverythingToTheTrash() {
        let helper = SystemLeftover(
            path: "/Library/PrivilegedHelperTools/com.old.app.helper",
            kind: .privilegedHelper,
            bundleID: "com.old.app.helper",
            bytes: 1,
            launchDaemonPlist: "/Library/LaunchDaemons/com.old.app.helper.plist"
        )
        let kext = SystemLeftover(
            path: "/Library/Extensions/Old Driver.kext",
            kind: .kernelExtension,
            bundleID: "com.old.driver",
            bytes: 1,
            launchDaemonPlist: nil
        )
        let command = SystemLeftoverRules.removalCommand(
            items: [helper, kext],
            trashFolder: "/Users/me/.Trash",
            stamp: 7,
            owner: "501:20"
        )
        #expect(command.contains("/bin/launchctl bootout 'system/com.old.app.helper'"))
        #expect(
            command.contains(
                "/bin/mv '/Library/PrivilegedHelperTools/com.old.app.helper' '/Users/me/.Trash/7-com.old.app.helper'"
            )
        )
        #expect(command.contains("'/Library/LaunchDaemons/com.old.app.helper.plist'"))
        #expect(command.contains("/bin/mv '/Library/Extensions/Old Driver.kext'"))
        #expect(command.contains("/usr/sbin/chown -R 501:20 "))
        #expect(!command.contains("bootout 'system/Old Driver"))
    }
}
