import MacDoctorCore
import SwiftUI

struct CheckDetailView: View {
    let model: SystemModel
    let check: DoctorCheck

    private var result: CheckResult? { model.checks.first { $0.id == check.id } }
    private var isRunning: Bool { model.runningChecks.contains(check.id) || model.isChecking }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let result {
                HStack(spacing: 14) {
                    Image(systemName: check.icon)
                        .font(.system(size: 30))
                        .foregroundStyle(result.status.color)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(result.summary).font(.title3.bold())
                        Text(check.about).font(.callout).foregroundStyle(.secondary)
                    }
                }
                Text("$ \(check.command)").font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.secondary)
                ScrollView {
                    Text(result.details.isEmpty ? "No output." : result.details)
                        .font(.system(.callout, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                }
                .background(
                    .quaternary.opacity(0.4),
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            } else {
                ScanPromptView(
                    icon: check.icon, title: check.title, message: check.about,
                    isScanning: isRunning,
                    actionTitle: "Run Check", action: { Task { await model.runCheck(check) } })
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .navigationTitle(check.title)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task { await model.runCheck(check) }
                } label: {
                    if isRunning {
                        ProgressView().controlSize(.small)
                    } else {
                        Label("Run Check", systemImage: "arrow.clockwise")
                    }
                }
                .disabled(isRunning)
            }
        }
    }
}
