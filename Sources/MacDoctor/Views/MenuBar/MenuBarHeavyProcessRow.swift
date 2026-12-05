import MacDoctorCore
import SwiftUI

/// A busy process with its "is this normal?" note and, when safe, a Quit button.
struct MenuBarHeavyProcessRow: View {
    let store: HealthStore
    let sample: ProcessSample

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
                        .foregroundStyle(.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer()
            if HealthStore.canQuit(sample) {
                if store.quitRequested.contains(sample.id) {
                    Button("Force Quit") { store.forceQuit(sample) }
                        .help("The app was asked to quit and is still running.")
                }
                else {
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
