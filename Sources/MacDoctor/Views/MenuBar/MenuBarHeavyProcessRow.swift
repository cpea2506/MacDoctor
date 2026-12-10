import MacDoctorCore
import SwiftUI

/// A busy process with a note on whether that is normal and, when safe, a Quit button.
struct MenuBarHeavyProcessRow: View {
    let store: HealthStore
    let sample: ProcessSample
    @State private var confirmingForceQuit = false

    var body: some View {
        HStack(spacing: 10) {
            FileIconView(path: sample.name, size: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(sample.shortName).lineLimit(1)
                Text("CPU \(Int(sample.cpu))% · \(sample.rssText)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let note = ProcessNotes.note(for: sample.name) {
                    Text(note)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer()
            if HealthStore.canQuit(sample) {
                if store.quitRequested.contains(sample.id) {
                    Button("Force Quit") { confirmingForceQuit = true }
                        .help("The app was asked to quit and is still running.")
                        .confirmationDialog(
                            "Force quit \(sample.shortName)?", isPresented: $confirmingForceQuit
                        ) {
                            Button("Force Quit", role: .destructive) { store.forceQuit(sample) }
                        } message: {
                            Text("Unsaved changes in \(sample.shortName) will be lost.")
                        }
                } else {
                    Button("Quit") { store.quit(sample) }
                }
            }
        }
        .controlSize(.small)
        .contextMenu {
            ShowInFinderButton(path: sample.name)
        }
    }
}
