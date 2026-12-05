import MacDoctorCore
import Testing

struct PluralTests {
    @Test func countedAgreesNounsWithCounts() {
        #expect(counted(1, "warning") == "1 warning")
        #expect(counted(3, "warning") == "3 warnings")
        #expect(counted(1, "entry") == "1 entry")
        #expect(counted(2, "entry") == "2 entries")
        #expect(counted(1, "startup item") == "1 startup item")
        #expect(counted(4, "startup item") == "4 startup items")
        #expect(counted(1, "day") == "1 day")
        #expect(counted(14, "day") == "14 days")
    }
}
