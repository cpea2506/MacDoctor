import MacDoctorCore
import Testing

struct ProcessNotesTests {
    @Test func explainsKnownSystemProcesses() {
        #expect(
            ProcessNotes.note(for: "/usr/libexec/kernel_task")?.contains("cool") == true
        )
        #expect(
            ProcessNotes.note(
                for: "/System/Library/Frameworks/CoreServices.framework/mds_stores"
            )
                != nil
        )
        #expect(ProcessNotes.note(for: "mdworker_shared") != nil)
    }

    @Test func staysQuietAboutOtherProcesses() {
        #expect(
            ProcessNotes.note(for: "/Applications/Safari.app/Contents/MacOS/Safari")
                == nil
        )
        #expect(ProcessNotes.note(for: "birdhouse") == nil)
    }
}
