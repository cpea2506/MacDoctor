import MacDoctorCore
import Testing

struct LeftoversTests {
    @Test func readsBundleIDsFromItemNames() {
        #expect(
            LeftoverScanner.bundleID(fromItemName: "com.google.Chrome", stripping: "")
                == "com.google.Chrome")
        #expect(
            LeftoverScanner.bundleID(fromItemName: "org.xquartz.X11.plist", stripping: ".plist")
                == "org.xquartz.X11")
        #expect(
            LeftoverScanner.bundleID(
                fromItemName: "io.tailscale.ipn.macsys.savedState", stripping: ".savedState")
                == "io.tailscale.ipn.macsys")
    }

    @Test func ignoresNamesThatAreNotBundleIDs() {
        for name in [
            "Google", "Code Cache", "com.apple.Safari", "com.apple.dt.Xcode", "group.com.foo.bar",
            "org.swift.swiftpm", "sh.brew.app", "a.b", "com..x.y",
            "Com.Foo.Bar", "x.y.z",
        ] {
            #expect(LeftoverScanner.bundleID(fromItemName: name, stripping: "") == nil, "\(name)")
        }
        // The suffix must be there, or the item is not what this folder holds.
        #expect(LeftoverScanner.bundleID(fromItemName: "com.foo.bar", stripping: ".plist") == nil)
    }

    @Test func helpersAndExtensionsBelongToTheirInstalledApp() {
        let installed: Set<String> = ["site.kaylees.Wipr2", "com.jivecode.vitals"]
        #expect(LeftoverScanner.belongsToInstalled("site.kaylees.Wipr2", installed: installed))
        #expect(
            LeftoverScanner.belongsToInstalled(
                "site.kaylees.Wipr2.WiprBlockerNetwork", installed: installed))
        #expect(!LeftoverScanner.belongsToInstalled("site.kaylees.Wipr2x", installed: installed))
        #expect(
            !LeftoverScanner.belongsToInstalled("com.riotgames.RiotClient", installed: installed))
    }
}
