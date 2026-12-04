import MacDoctorCore
import Testing

struct MenuBarLogicTests {
    private func sample(_ name: String, id: Int = 500, uid: UInt32 = 501) -> ProcessSample {
        ProcessSample(id: id, uid: uid, cpu: 90, rssKB: 1_000, name: name)
    }

    @Test func offersToQuitOrdinaryUserApps() {
        let app = sample("/Applications/Safari.app/Contents/MacOS/Safari")
        #expect(ProcessGuard.canQuit(app, currentUID: 501, ownPID: 9_999))
    }

    @Test func neverOffersSystemOrForeignProcesses() {
        #expect(
            !ProcessGuard.canQuit(sample("/sbin/launchd", id: 1), currentUID: 501, ownPID: 9_999))
        #expect(!ProcessGuard.canQuit(sample("kernel_task"), currentUID: 501, ownPID: 9_999))
        #expect(
            !ProcessGuard.canQuit(
                sample("/System/Library/CoreServices/Finder.app/Contents/MacOS/Finder"),
                currentUID: 501, ownPID: 9_999))
        #expect(
            !ProcessGuard.canQuit(
                sample("/usr/libexec/logd", uid: 0), currentUID: 501, ownPID: 9_999))
    }

    @Test func neverOffersMacDoctorItself() {
        #expect(
            !ProcessGuard.canQuit(sample("/x/MacDoctor", id: 4_242), currentUID: 501, ownPID: 4_242)
        )
        #expect(
            !ProcessGuard.canQuit(sample("/x/other", id: 4_242), currentUID: 501, ownPID: 4_242))
    }

    @Test func adminScriptQuotesAndEscapes() {
        #expect(AdminScript.quote("it's") == #"'it'\''s'"#)
        let script = AdminScript.shell(#"echo "hi""#, prompt: "Go")
        #expect(script.contains(#"do shell script "echo \"hi\"""#))
        #expect(script.hasSuffix("with administrator privileges"))
    }

    @Test func warningsListOnlyTrueCauses() {
        var health = HealthSnapshot()
        #expect(MenuBarSummary.warnings(health: health, brokenStartupItems: 0).isEmpty)

        health.lowPowerMode = true
        health.thermal = .serious
        health.diskFreeFraction = 0.04
        health.restartSuggested = true
        health.uptimeSummary = "20 days since last restart"
        let lines = MenuBarSummary.warnings(health: health, brokenStartupItems: 2)
        #expect(lines.count == 5)
        #expect(lines.contains { $0.contains("Low Power Mode") })
        #expect(lines.contains { $0.contains("4% free") })
        #expect(lines.contains { $0.contains("2 startup items") })
        #expect(lines.contains { $0.contains("20 days") })
    }
}
