import Foundation
import MacDoctorCore
import Testing

struct PermissionsTests {
    private func entry(
        _ client: String,
        type: Int = 0,
        auth: Int = 2,
        service: String = "kTCCServiceAccessibility"
    ) -> PermissionEntry {
        PermissionEntry(
            service: service,
            client: client,
            clientType: type,
            authValue: auth,
            lastModified: Date(timeIntervalSince1970: 0)
        )
    }

    @Test func parserReadsRowsAndCollapsesDuplicates() {
        let json = """
            [{"service":"kTCCServiceAccessibility","client":"a.b","client_type":0,"auth_value":0,"last_modified":100},
             {"service":"kTCCServiceAccessibility","client":"a.b","client_type":0,"auth_value":2,"last_modified":50},
             {"service":"kTCCServiceListenEvent","client":"/usr/bin/x","client_type":1,"auth_value":2,"last_modified":10}]
            """
        let entries = PermissionParser.entries(fromJSON: json)
        #expect(entries.count == 2)
        let merged = entries.first { $0.client == "a.b" }
        #expect(merged?.authValue == 2)  // any allowing row wins
        #expect(merged?.lastModified == Date(timeIntervalSince1970: 100))  // newest row
    }

    @Test func parserToleratesNothingAndNoise() {
        #expect(PermissionParser.entries(fromJSON: "").isEmpty)
        #expect(
            PermissionParser.entries(fromJSON: "Error: unable to open database file")
                .isEmpty
        )
        #expect(PermissionParser.entries(fromJSON: "[not json").isEmpty)
    }

    @Test func onlyAMissAtBothLookupsIsNotFound() {
        let app = entry("com.example.gone")
        #expect(
            PermissionAudit.status(
                for: app,
                foundByLaunchServices: false,
                foundBySpotlight: false
            )
                == .notFound
        )
        #expect(
            PermissionAudit.status(
                for: app,
                foundByLaunchServices: true,
                foundBySpotlight: false
            )
                == .installed
        )
        #expect(
            PermissionAudit.status(
                for: app,
                foundByLaunchServices: false,
                foundBySpotlight: true
            )
                == .installed
        )
    }

    @Test func appleAndPathClientsAreNeverRemovable() {
        let apple = entry("com.apple.screensharing.agent")
        let tool = entry("/usr/libexec/sshd-keygen-wrapper", type: 1)
        #expect(
            PermissionAudit.status(
                for: apple,
                foundByLaunchServices: false,
                foundBySpotlight: false
            ) == .kept
        )
        #expect(
            PermissionAudit.status(
                for: tool,
                foundByLaunchServices: false,
                foundBySpotlight: false
            )
                == .kept
        )
    }

    @Test func spotlightQueryJoinsAndDropsQuotes() {
        let query = PermissionAudit.spotlightQuery(ids: ["a.b", "it's.c"])
        #expect(
            query
                == "kMDItemCFBundleIdentifier == 'a.b' || kMDItemCFBundleIdentifier == 'its.c'"
        )
    }

    @Test func servicesGetFriendlyNamesAndOrder() {
        #expect(
            PermissionServices.name(for: "kTCCServiceSystemPolicyAllFiles")
                == "Full Disk Access"
        )
        #expect(
            PermissionServices.name(for: "kTCCServiceSystemPolicyDesktopFolder")
                == "System Policy Desktop Folder"
        )
        let sorted = PermissionServices.sorted([
            "kTCCServiceZed", "kTCCServiceAccessibility",
            "kTCCServiceSystemPolicyAllFiles",
        ])
        #expect(
            sorted == [
                "kTCCServiceSystemPolicyAllFiles", "kTCCServiceAccessibility",
                "kTCCServiceZed",
            ]
        )
    }

    @Test func onlyPlainBundleIDsBecomeStubs() {
        #expect(StubBundle.isSafeBundleID("com.example.App-2_x"))
        for bad in ["", ".hidden", "a/b", "a b", "../x", "a..b", "a;rm", "x'y", "é.app"] {
            #expect(!StubBundle.isSafeBundleID(bad), "\(bad)")
        }
    }

    @Test func stubPlistCarriesTheIdentifier() {
        let plist = StubBundle.infoPlist(bundleID: "com.example.gone")
        #expect(
            plist.contains(
                "<key>CFBundleIdentifier</key><string>com.example.gone</string>"
            )
        )
        #expect(plist.contains("<string>APPL</string>"))
    }

    @Test func tccutilNameDropsThePrefix() {
        #expect(
            StubBundle.tccutilService(for: "kTCCServiceSystemPolicyAllFiles")
                == "SystemPolicyAllFiles"
        )
        #expect(StubBundle.tccutilService(for: "Other") == "Other")
    }

    @Test func entriesWithoutAnAppGetAReadableName() {
        #expect(entry("org.example.Monitor").displayName == "Monitor")
        #expect(entry("com.example.Cleaner").displayName == "Cleaner")
        #expect(
            entry("com.example.Helper.4DB4563826BAD0EB2F6AB0C1").displayName
                == "Helper"
        )
        #expect(
            entry("/usr/libexec/sshd-keygen-wrapper", type: 1).displayName
                == "sshd-keygen-wrapper"
        )
    }
}

struct PermissionAdminCommandTests {
    private let lsregister = "/System/LS/lsregister"

    @Test func buildsOneQuotedStepPerApp() {
        let command = StubBundle.adminResetCommand(
            resets: [
                (
                    "kTCCServiceAccessibility", "com.example.Old",
                    "/Users/me/stubs/com.example.Old.app"
                ),
                (
                    "kTCCServiceAccessibility", "com.example.Gone",
                    "/Users/me/stubs/com.example.Gone.app"
                ),
            ],
            lsregister: lsregister
        )
        #expect(
            command?.contains("/usr/bin/tccutil reset 'Accessibility' 'com.example.Old'")
                == true
        )
        #expect(
            command?.contains("/usr/bin/tccutil reset 'Accessibility' 'com.example.Gone'")
                == true
        )
        #expect(
            command?
                .contains(
                    "'/System/LS/lsregister' -f '/Users/me/stubs/com.example.Old.app'"
                )
                == true
        )
        #expect(
            command?
                .contains(
                    "'/System/LS/lsregister' -u '/Users/me/stubs/com.example.Old.app'"
                )
                == true
        )
    }

    @Test func skipsUnsafeIdentifiersAndReturnsNothingWhenNoneAreLeft() {
        #expect(
            StubBundle.adminResetCommand(
                resets: [("kTCCServiceAccessibility", "x; rm -rf ~", "/tmp/x.app")],
                lsregister: lsregister
            ) == nil
        )
        #expect(StubBundle.adminResetCommand(resets: [], lsregister: lsregister) == nil)
    }
}

struct TCCClientTests {
    @Test func acceptsNamesWithSpacesAndColonsThatUnityGamesRegister() {
        #expect(StubBundle.isSafeTCCClient("unity.Example Studio.Sample Game"))
        #expect(StubBundle.isSafeTCCClient("unity.Example Studio.Game: Subtitle"))
        #expect(StubBundle.isSafeTCCClient("com.example.App-2_x"))
    }

    @Test func stillRefusesAnythingThatCouldEscapeAQuoteOrAPath() {
        for bad in [
            "", " leading", "a/b", "a;b", "a$(x)", "a`x`", "a\"b", "a'b", "a..b", "a\nb",
        ] {
            #expect(!StubBundle.isSafeTCCClient(bad), "\(bad)")
        }
    }

    @Test func escapesTheIdentifierInTheStandInPlist() {
        let plist = StubBundle.infoPlist(bundleID: "unity.A & B")
        #expect(plist.contains("<string>unity.A &amp; B</string>"))
    }
}
