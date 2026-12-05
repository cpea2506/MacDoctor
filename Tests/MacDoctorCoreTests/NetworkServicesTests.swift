import MacDoctorCore
import Testing

struct NetworkServicesTests {
    private let output = """
        An asterisk (*) denotes that a network service is disabled.
        (1) Wi-Fi
        (Hardware Port: Wi-Fi, Device: en0)

        (2) Thunderbolt 1
        (Hardware Port: Thunderbolt 1, Device: en1)

        (3) Example VPN
        (Hardware Port: io.example.vpn.macsys, Device: )

        (*) Old VPN
        (Hardware Port: com.example.oldvpn, Device: )
        """

    @Test func parsesNamesPortsAndDevices() {
        let services = NetworkServices.parse(output)
        #expect(
            services.map(\.name) == ["Wi-Fi", "Thunderbolt 1", "Example VPN", "Old VPN"]
        )
        #expect(services[0].device == "en0")
        #expect(services[2].device == "")
        #expect(!services[0].isDisabled)
        #expect(services[3].isDisabled)
    }

    @Test func onlyVirtualServicesHaveAnOwnerApp() {
        let services = NetworkServices.parse(output)
        #expect(services[0].ownerBundleID == nil)
        #expect(services[1].ownerBundleID == nil)
        #expect(services[2].ownerBundleID == "io.example.vpn.macsys")
        #expect(services[3].ownerBundleID == "com.example.oldvpn")
    }

    @Test func removalCommandQuotesNames() {
        #expect(
            NetworkServices.removalCommand(names: ["Old VPN", "Joe's"])
                == "/usr/sbin/networksetup -removenetworkservice 'Old VPN'; "
                + #"/usr/sbin/networksetup -removenetworkservice 'Joe'\''s'"#
        )
        #expect(NetworkServices.parse("").isEmpty)
    }
}
