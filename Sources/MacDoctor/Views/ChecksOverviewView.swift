import SwiftUI

struct ChecksOverviewView: View {
    let model: SystemModel

    private var sections: [String] {
        ["Security", "Software", "Hardware"]
    }

    var body: some View {
        Group {
            if model.checks.isEmpty {
                ScanPromptView(
                    icon: "stethoscope",
                    title: model.isChecking ? "Running checks…" : "System checkup",
                    message:
                        "Security, Homebrew, updates, battery, disk health and backups. Everything is read-only.",
                    isScanning: model.isChecking,
                    actionTitle: "Run Checks",
                    action: { Task { await model.runChecks() } }
                )
            } else {
                List {
                    ForEach(sections, id: \.self) { section in
                        Section(section) {
                            ForEach(model.checks.filter { $0.section == section }) {
                                CheckSummaryRow(result: $0)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Doctors")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task { await model.runChecks() }
                } label: {
                    if model.isChecking {
                        ProgressView().controlSize(.small)
                    } else {
                        Label("Run Checks", systemImage: "arrow.clockwise")
                    }
                }
                .disabled(model.isChecking)
            }
        }
    }
}
