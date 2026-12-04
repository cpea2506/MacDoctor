import Foundation
import MacDoctorCore
import Testing

struct AppScannerAndStartupItemsTests {
    @Test func architectureFromFileOutput() {
        #expect(
            AppScanner.architecture(fromFileOutput: "Mach-O universal binary [x86_64] [arm64]")
                == .native)
        #expect(
            AppScanner.architecture(fromFileOutput: "Mach-O 64-bit executable x86_64") == .intel)
        #expect(AppScanner.architecture(fromFileOutput: "") == .unknown)
    }

    @Test func lastUsedParsesMdls() {
        #expect(AppScanner.lastUsed(fromMdls: "2026-11-30 10:00:00 +0000") != nil)
        #expect(AppScanner.lastUsed(fromMdls: "(null)") == nil)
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

    @Test func adminScriptQuotesPathsAndAsksForPassword() {
        let script = StartupItem.adminRemovalScript(
            label: "x", path: "/Library/LaunchDaemons/it's.plist", trashPath: "/t/a.plist",
            domain: "system",
            owner: "501:20")
        #expect(script.hasSuffix("with administrator privileges"))
        #expect(script.contains("bootout system"))
        #expect(script.contains(#"'/Library/LaunchDaemons/it'\\''s.plist'"#))
    }

    @Test func loginItemScriptEscapesQuotes() {
        #expect(
            StartupItem.removeLoginItemScript(name: #"My "App""#)
                == #"tell application "System Events" to delete login item "My \"App\"""#)
    }
}
