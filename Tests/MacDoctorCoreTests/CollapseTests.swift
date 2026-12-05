import MacDoctorCore
import Testing

struct CollapseTests {
    private func item(_ path: String, _ mb: Int64) -> DiskItem {
        DiskItem(bytes: mb * 1_048_576, path: path)
    }

    @Test func aFolderMostlyExplainedByOneSubfolderGivesWayToIt() {
        let items = [
            item("/h/Library/Mail", 2500), item("/h/Library/Mail/V10", 2500),
            item("/h/Library/Mail/V10/account", 1800),
        ]
        // Mail is all V10, and V10 is mostly the account. Only the account tells it precisely.
        #expect(
            SystemParsers.collapsingNested(items).map(\.path) == [
                "/h/Library/Mail/V10/account"
            ]
        )
    }

    @Test func aFolderOfManySmallPartsStays() {
        let items = [
            item("/h/Library/Containers", 3500), item("/h/Library/Containers/a", 1300),
            item("/h/Library/Containers/b", 1300), item("/h/Library/Containers/c", 900),
        ]
        #expect(SystemParsers.collapsingNested(items).count == 4)
    }

    @Test func siblingsAreIndependent() {
        let items = [item("/h/a", 100), item("/h/b", 100)]
        #expect(SystemParsers.collapsingNested(items).count == 2)
    }
}
