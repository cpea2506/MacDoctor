import MacDoctorCore
import SwiftUI

/// A busy process with its "is this normal?" note and, when safe, a Quit button.
struct MenuBarHeavyProcessRow: View {
    let model: SystemModel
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
            if model.canQuit(sample) {
                if model.quitRequested.contains(sample.id) {
                    Button("Force Quit") { model.forceQuit(sample) }
                        .help("The app was asked to quit and is still running.")
                } else {
                    Button("Quit") { model.quit(sample) }
                }
            }
        }
        .controlSize(.small)
        .contextMenu {
            ShowInFinderButton(path: sample.name, reason: "no file: part of macOS itself")
        }
    }
}
