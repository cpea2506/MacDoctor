import MacDoctorCore
import Testing

struct WiFiNetworksTests {
    @Test func findsTheWiFiDevice() {
        let ports = """
            Hardware Port: Ethernet Adapter (en3)
            Device: en3
            Ethernet Address: aa

            Hardware Port: Wi-Fi
            Device: en0
            Ethernet Address: bb
            """
        #expect(WiFiNetworks.device(fromHardwarePorts: ports) == "en0")
        #expect(
            WiFiNetworks.device(fromHardwarePorts: "Hardware Port: Thunderbolt\nDevice: en5") == nil
        )
    }

    @Test func onlyPlainDevicesAreAccepted() {
        #expect(WiFiNetworks.isSafeDevice("en0"))
        #expect(WiFiNetworks.isSafeDevice("en12"))
        for bad in ["", "en", "eth0", "en0;rm", "en 0"] {
            #expect(!WiFiNetworks.isSafeDevice(bad), "\(bad)")
        }
    }

    @Test func readsNamesWithSpaces() {
        let list = "Preferred networks on en0:\n\tHome 5G\n\tCafe  Wifi\n\t\n"
        #expect(WiFiNetworks.names(fromList: list) == ["Home 5G", "Cafe  Wifi"])
        #expect(WiFiNetworks.names(fromList: "").isEmpty)
    }

    @Test func readsTheConnectedNetwork() {
        let profiler = """
            Wi-Fi:
                  Current Network Information:
                    Home 5G:
                      PHY Mode: 802.11ax
            """
        #expect(WiFiNetworks.connected(fromProfiler: profiler) == "Home 5G")
        #expect(
            WiFiNetworks.connected(
                fromProfiler: profiler.replacingOccurrences(of: "Home 5G", with: "<redacted>"))
                == nil)
        #expect(WiFiNetworks.connected(fromProfiler: "Wi-Fi:\n  Status: Off") == nil)
    }

    @Test func removalCommandQuotesEveryName() {
        let command = WiFiNetworks.removalCommand(device: "en0", names: ["Home 5G", "Joe's"])
        #expect(
            command
                == "/usr/sbin/networksetup -removepreferredwirelessnetwork en0 'Home 5G'; "
                + #"/usr/sbin/networksetup -removepreferredwirelessnetwork en0 'Joe'\''s'"#)
    }
}
