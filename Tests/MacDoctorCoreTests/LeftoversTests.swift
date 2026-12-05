import MacDoctorCore
import Testing

struct LeftoversTests {
    @Test func readsBundleIDsFromItemNames() {
        #expect(
            LeftoverScanner.bundleID(fromItemName: "com.acme.browser", stripping: "")
                == "com.acme.browser"
        )
        #expect(
            LeftoverScanner.bundleID(
                fromItemName: "org.example.Server.plist",
                stripping: ".plist"
            )
                == "org.example.Server"
        )
        #expect(
            LeftoverScanner.bundleID(
                fromItemName: "io.example.vpn.macsys.savedState",
                stripping: ".savedState"
            )
                == "io.example.vpn.macsys"
        )
    }

    @Test func ignoresNamesThatAreNotBundleIDs() {
        for name in [
            "Vendor", "Code Cache", "com.apple.Safari", "com.apple.dt.Xcode",
            "group.com.foo.bar",
            "org.swift.swiftpm", "sh.brew.app", "a.b", "com..x.y",
            "Com.Foo.Bar", "x.y.z",
        ] {
            #expect(
                LeftoverScanner.bundleID(fromItemName: name, stripping: "") == nil,
                "\(name)"
            )
        }
        // The suffix must be there, or the item is not what this folder holds.
        #expect(
            LeftoverScanner.bundleID(fromItemName: "com.foo.bar", stripping: ".plist")
                == nil
        )
    }

    @Test func helpersAndExtensionsBelongToTheirInstalledApp() {
        let installed: Set<String> = ["org.example.Notes", "org.example.Monitor"]
        #expect(
            LeftoverScanner.belongsToInstalled("org.example.Notes", installed: installed)
        )
        #expect(
            LeftoverScanner.belongsToInstalled(
                "org.example.Notes.Helper",
                installed: installed
            )
        )
        #expect(
            !LeftoverScanner.belongsToInstalled(
                "org.example.Notesx",
                installed: installed
            )
        )
        #expect(
            !LeftoverScanner.belongsToInstalled("org.example.Other", installed: installed)
        )
    }
}
