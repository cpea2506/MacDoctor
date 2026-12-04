import MacDoctorCore
import Testing

struct AppRemovalTests {
    private let list = """
        [
          {"name": "Discord", "uninstall_name": "discord", "path": "/Applications/Discord.app", "size": "539MB"},
          {"name": "Wipr", "uninstall_name": "Wipr", "path": "/Applications/Wipr.localized/Wipr.app", "size": "14MB"}
        ]
        """

    @Test func findsTheNameMoleAcceptsByPath() {
        #expect(
            AppRemoval.moleName(forAppAt: "/Applications/Discord.app", fromList: list) == "discord")
        #expect(AppRemoval.moleName(forAppAt: "/Applications/Nope.app", fromList: list) == nil)
        #expect(AppRemoval.moleName(forAppAt: "/x", fromList: "not json") == nil)
    }

    @Test func toleratesLogLinesBeforeTheJSON() {
        #expect(
            AppRemoval.moleName(
                forAppAt: "/Applications/Discord.app", fromList: "Loading…\n" + list)
                == "discord")
    }

    @Test func buildsAQuotedTerminalCommand() {
        let command = AppRemoval.moleCommand(uninstallName: "it's")
        #expect(command == #"mo uninstall 'it'\''s'"#)
        let script = AppRemoval.terminalScript(running: command)
        #expect(script.contains("tell application \"Terminal\""))
        #expect(script.contains(#"do script "mo uninstall 'it'\\''s'""#))
    }
}
