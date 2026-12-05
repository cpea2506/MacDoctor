import Foundation
import MacDoctorCore
import Testing

struct StartupUsageTests {
    private func item(_ label: String, scope: String, program: String = "") -> StartupItem {
        StartupItem(
            label: label, scope: scope, path: "\(scope):\(label)", program: program,
            status: .active)
    }

    @Test func addsUpTheProcessesOfEachItem() {
        let agent = item("org.example.sync", scope: "User Agent", program: "/opt/example/sync")
        let login = item("Example", scope: "Login Item")
        let idle = item("org.example.idle", scope: "User Agent", program: "/opt/example/idle")
        let samples = [
            ProcessSample(id: 1, cpu: 2, rssKB: 100, name: "/opt/example/sync"),
            ProcessSample(id: 2, cpu: 3, rssKB: 50, name: "/opt/example/sync"),
            ProcessSample(
                id: 3, cpu: 1, rssKB: 900, name: "/Applications/Example.app/Contents/MacOS/Example"),
        ]
        let usage = StartupItem.usage(of: [agent, login, idle], in: samples)
        #expect(usage[agent.id]?.rssKB == 150)
        #expect(usage[agent.id]?.cpu == 5)
        #expect(usage[login.id]?.rssKB == 900)
        #expect(usage[idle.id] == nil)
    }
}

struct AppScannerAndStartupItemsTests {
    @Test func architectureFromCPUTypes() {
        #expect(AppScanner.architecture(fromCPUTypes: [16_777_223, 16_777_228]) == .native)
        #expect(AppScanner.architecture(fromCPUTypes: [16_777_228]) == .native)
        #expect(AppScanner.architecture(fromCPUTypes: [16_777_223]) == .intel)
        #expect(AppScanner.architecture(fromCPUTypes: []) == .unknown)
    }

    @Test func startupFlagsMissingProgram() {
        let plist: [String: Any] = ["Label": "x.y", "ProgramArguments": ["/gone/bin"]]
        let item = StartupItem.parse(
            plist, path: "/a/x.plist", scope: "Daemon", exists: { _ in false })
        #expect(item.status == .missing)
    }

    @Test func systemWideItemsNeedAdmin() {
        func item(_ scope: String) -> StartupItem {
            StartupItem(label: "x", scope: scope, path: "/p", program: "", status: .active)
        }
        #expect(item("Daemon").needsAdmin)
        #expect(item("Global Agent").needsAdmin)
        #expect(!item("User Agent").needsAdmin)
        #expect(!item("Login Item").needsAdmin)
    }

    @Test func adminCommandQuotesPaths() {
        let command = StartupItem.adminRemovalCommand(
            path: "/Library/LaunchDaemons/it's.plist", trashPath: "/t/a.plist", domain: "system",
            owner: "501:20")
        #expect(command.contains("bootout system"))
        #expect(command.contains(#"'/Library/LaunchDaemons/it'\''s.plist'"#))
        #expect(command.hasSuffix("/usr/sbin/chown 501:20 '/t/a.plist'"))
    }

    @Test func loginItemScriptEscapesQuotes() {
        #expect(
            StartupItem.removeLoginItemScript(name: #"My "App""#)
                == #"tell application "System Events" to delete login item "My \"App\"""#)
    }

    @Test func startupItemsPickTheirVerb() {
        func item(_ scope: String) -> StartupItem {
            StartupItem(label: "Helper", scope: scope, path: "/p", program: "", status: .active)
        }
        #expect(item("Login Item").removalWording.button == "Remove “Helper”…")
        #expect(item("User Agent").removalWording.button == "Move “Helper” to Trash…")
        #expect(item("Daemon").removalWording.button == "Move “Helper” to Trash…")
    }
}

struct BackgroundItemsTests {
    private let dump = """
        Records for UID 501 : ABCD
         #1:
                       UUID: 1111
                       Name: Example Sync
             Developer Name: Example Corp
                       Type: legacy agent (0x8)
                Disposition: [enabled, allowed, visible, notified] (0xb)
                 Identifier: org.example.sync
            Executable Path: /opt/example/sync
         #2:
                       UUID: 2222
                       Name: Example Sync
             Developer Name: Example Corp
                Disposition: [enabled, allowed, visible, notified] (0xb)
            Executable Path: /opt/example/sync
         #3:
                       Name: Apple Thing
             Developer Name: Apple Inc.
                Disposition: [enabled, allowed, visible, notified] (0xb)
         #4:
                       Name: Quiet Helper
                Disposition: [disabled, allowed, visible, notified] (0xa)
         #5:
                       Developer Name: No Name
                Disposition: [enabled] (0x1)
        """

    @Test func listsEnabledItemsFromOtherDevelopersOnce() {
        let items = StartupItem.backgroundItems(fromDumpBTM: dump)
        #expect(items.map(\.label) == ["Example Sync"])
        #expect(items.first?.scope == "Background Item")
        #expect(items.first?.program == "/opt/example/sync")
        #expect(items.first?.isRemovable == false)
    }

    @Test func skipsAppleLegacyDaemonsInRealOutput() {
        let real = """
            Records for UID -2 : FFFFEEEE-DDDD-CCCC-BBBB-AAAAFFFFFFFE
             Items:
             #1:
                             Name: (null)
                   Developer Name: (null)
                             Type: developer (0x20)
                      Disposition: [disabled, allowed, not notified] (0x2)
                       Identifier: Unknown Developer
                Embedded Item Identifiers:
                #1: 16.com.apple.accountsd.helper
             #2:
                             Name: bash
                   Developer Name: (null)
                             Type: legacy daemon (0x10010)
                      Disposition: [enabled, disallowed, notified] (0x9)
                       Identifier: 16.com.apple.accountsd.helper
                              URL: /Library/LaunchDaemons/com.apple.accountsd.helper.plist
                  Executable Path: /bin/bash
             #3:
                             Name: example-helper
                   Developer Name: Example Corp
                             Type: legacy daemon (0x10010)
                      Disposition: [enabled, allowed, notified] (0xb)
                       Identifier: 16.org.example.helper
                              URL: /Library/LaunchDaemons/org.example.helper.plist
                  Executable Path: /Library/PrivilegedHelperTools/org.example.helper
            """
        let items = StartupItem.backgroundItems(fromDumpBTM: real)
        #expect(items.map(\.label) == ["example-helper"])
    }

    @Test func ignoresTextThatIsNotADump() {
        #expect(StartupItem.backgroundItems(fromDumpBTM: "").isEmpty)
        #expect(StartupItem.backgroundItems(fromDumpBTM: "sfltool: must be run as root").isEmpty)
    }
}
