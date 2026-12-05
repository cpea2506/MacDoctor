import MacDoctorCore
import Testing

struct RemovalWordingTests {
    @Test func subjectNamesOneItemAndCountsMany() {
        #expect(RemovalWording.subject(name: "Slack", count: 1) == "“Slack”")
        #expect(RemovalWording.subject(count: 1) == "1 item")
        #expect(RemovalWording.subject(name: "Slack", count: 3) == "3 items")
        #expect(RemovalWording.subject(count: 12, size: "640 MB") == "12 items (640 MB)")
        #expect(
            RemovalWording.subject(count: 56, singular: "entry", plural: "entries") == "56 entries")
    }

    @Test func onlyConfirmedButtonsEndWithAnEllipsis() {
        for kind in [RemovalKind.delete, .remove] {
            #expect(RemovalWording(kind, subject: "3 items").button.hasSuffix("…"))
        }
        #expect(!RemovalWording(.trash, subject: "3 items").button.hasSuffix("…"))
    }

    @Test func trashWording() {
        let wording = RemovalWording(.trash, subject: "“Slack”")
        #expect(wording.button == "Move “Slack” to Trash")
        #expect(wording.dialogTitle == "Move “Slack” to the Trash?")
        #expect(wording.confirm == "Move to Trash")
        #expect(wording.done == "Moved “Slack” to the Trash.")
        #expect(wording.failure("busy") == "Could not move “Slack” to the Trash: busy")
    }

    @Test func deleteWording() {
        let wording = RemovalWording(.delete, subject: "12 items (640 MB)")
        #expect(wording.button == "Delete 12 items (640 MB)…")
        #expect(wording.dialogTitle == "Delete 12 items (640 MB)?")
        #expect(wording.confirm == "Delete")
        #expect(wording.done == "Deleted 12 items (640 MB).")
    }

    @Test func removeWording() {
        let wording = RemovalWording(.remove, subject: "56 entries")
        #expect(wording.button == "Remove 56 entries…")
        #expect(wording.confirm == "Remove")
        #expect(wording.done == "Removed 56 entries.")
        #expect(wording.failure("no") == "Could not remove 56 entries: no")
    }

    @Test func messageStartsWithTheOutcome() {
        #expect(
            RemovalWording(.trash, subject: "x").message("Settings stay behind.")
                == "You can put it back from the Trash. Settings stay behind.")
        #expect(
            RemovalWording(.delete, subject: "x").message("Apps rebuild them.")
                == "This cannot be undone. Apps rebuild them.")
        #expect(RemovalWording(.remove, subject: "x").message("Details.") == "Details.")
    }
}
