import Foundation
import MacDoctorCore
import Testing

struct AppScannerAndStartupItemsTests {
    @Test func architectureFromCPUTypes() {
        #expect(
            AppScanner.architecture(fromCPUTypes: [16_777_223, 16_777_228]) == .native
        )
        #expect(AppScanner.architecture(fromCPUTypes: [16_777_228]) == .native)
        #expect(AppScanner.architecture(fromCPUTypes: [16_777_223]) == .intel)
        #expect(AppScanner.architecture(fromCPUTypes: []) == .unknown)
    }

    @Test func startupFlagsMissingProgram() {
        let plist: [String: Any] = ["Label": "x.y", "ProgramArguments": ["/gone/bin"]]
        let item = StartupItem.parse(
            plist,
            path: "/a/x.plist",
            scope: "Daemon",
            exists: { _ in false }
        )
        #expect(item.status == .missing)
    }

    @Test func systemWideItemsNeedAdmin() {
        func item(_ scope: String) -> StartupItem {
            StartupItem(
                label: "x",
                scope: scope,
                path: "/p",
                program: "",
                status: .active
            )
        }
        #expect(item("Daemon").needsAdmin)
        #expect(item("Global Agent").needsAdmin)
        #expect(!item("User Agent").needsAdmin)
        #expect(!item("Login Item").needsAdmin)
    }

    @Test func adminCommandQuotesPaths() {
        let command = StartupItem.adminRemovalCommand(
            path: "/Library/LaunchDaemons/it's.plist",
            trashPath: "/t/a.plist",
            domain: "system",
            owner: "501:20"
        )
        #expect(command.contains("bootout system"))
        #expect(command.contains(#"'/Library/LaunchDaemons/it'\''s.plist'"#))
        #expect(command.hasSuffix("/usr/sbin/chown 501:20 '/t/a.plist'"))
    }

    @Test func loginItemScriptEscapesQuotes() {
        #expect(
            StartupItem.removeLoginItemScript(name: #"My "App""#)
                == #"tell application "System Events" to delete login item "My \"App\"""#
        )
    }

    @Test func startupItemsPickTheirVerb() {
        func item(_ scope: String) -> StartupItem {
            StartupItem(
                label: "Helper",
                scope: scope,
                path: "/p",
                program: "",
                status: .active
            )
        }
        #expect(item("Login Item").removalWording.button == "Remove “Helper”…")
        #expect(item("User Agent").removalWording.button == "Move “Helper” to Trash…")
        #expect(item("Daemon").removalWording.button == "Move “Helper” to Trash…")
    }
}
