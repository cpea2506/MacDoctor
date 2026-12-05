import Foundation
import MacDoctorCore
import Testing

struct SimulatorRuntimesTests {
    private func entry(
        _ id: String, version: String, state: String = "Ready", deletable: Bool = true,
        used: String? = nil, platform: String = "iphonesimulator"
    ) -> String {
        let last = used.map { "\"lastUsedAt\": \"\($0)\"," } ?? ""

        return """
            "\(id)": { "identifier": "\(id)", "deletable": \(deletable), "state": "\(state)",
              "version": "\(version)", "sizeBytes": 5000000000, \(last)
              "platformIdentifier": "com.apple.platform.\(platform)" }
            """
    }

    private let a = "11111111-1111-1111-1111-111111111111"
    private let b = "22222222-2222-2222-2222-222222222222"
    private let c = "33333333-3333-3333-3333-333333333333"

    @Test func readsReadyDeletableRuntimes() {
        let json =
            "{"
            + [
                entry(a, version: "26.1"), entry(b, version: "26.0", state: "Unusable"),
                entry(c, version: "25.0", deletable: false),
                "\"bad\": { \"identifier\": \"not-a-uuid\" }",
            ].joined(separator: ",") + "}"
        let runtimes = SimulatorRuntimes.parse(json: json)
        #expect(runtimes.map(\.id) == [a])
        #expect(runtimes[0].name == "iOS 26.1")
        #expect(runtimes[0].bytes == 5_000_000_000)
        #expect(SimulatorRuntimes.parse(json: "nonsense").isEmpty)
    }

    @Test func keepsTheNewestPerPlatformAndRecentlyUsedOnes() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let old = SimulatorRuntime(
            id: a, platform: "iOS", version: "9.0", bytes: 1, lastUsed: nil)
        let used = SimulatorRuntime(
            id: b, platform: "iOS", version: "10.0", bytes: 2,
            lastUsed: now.addingTimeInterval(-10 * 86_400))
        let newest = SimulatorRuntime(
            id: c, platform: "iOS", version: "11.0", bytes: 3, lastUsed: nil)
        let watch = SimulatorRuntime(
            id: "d", platform: "watchOS", version: "1.0", bytes: 4, lastUsed: nil)
        #expect(SimulatorRuntimes.unused([old, used, newest, watch], now: now) == [old])
    }

    @Test func comparesVersionsAsNumbers() {
        let nine = SimulatorRuntime(id: a, platform: "iOS", version: "9.0", bytes: 1, lastUsed: nil)
        let ten = SimulatorRuntime(id: b, platform: "iOS", version: "10.0", bytes: 1, lastUsed: nil)
        #expect(SimulatorRuntimes.unused([nine, ten]) == [nine])
    }
}
