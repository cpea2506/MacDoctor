import AppKit
import MacDoctorCore
import SwiftUI

/// One page per doctor check: verdict first, then what to do about it, then the evidence.
struct CheckDetailView: View {
    let store: ChecksStore
    let check: DoctorCheck

    private var result: CheckResult? { store.results.first { $0.id == check.id } }
    private var isRunning: Bool { store.running.contains(check.id) || store.isChecking }

    var body: some View {
        Group {
            if let result {
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        verdictCard(result)
                        section("What this checks") {
                            Text(check.about).foregroundStyle(.secondary)
                        }
                        if result.status == .warn || result.status == .critical {
                            remedySection
                        }
                        evidenceSection(result)
                    }
                    .padding(WindowLayout.pageInset)
                    .frame(maxWidth: 720, alignment: .leading)
                    .frame(maxWidth: .infinity)
                }
            } else {
                ScanPromptView(
                    icon: check.icon, title: check.title, message: check.about,
                    isScanning: isRunning || !check.isSlow, actionTitle: "Run Check",
                    action: { Task { await store.run(check) } })
            }
        }
        .navigationTitle(check.title)
        .focusedSceneValue(
            \.pageActions,
            PageActions(
                scanTitle: "Run Check",
                scan: check.isSlow && !isRunning ? { Task { await store.run(check) } } : nil)
        )
        // Quick checks refresh on open. A slow one runs once, then waits for the button.
        .task(id: check.id) {
            if !check.isSlow || result == nil {
                await store.run(check)
            }
        }
        .toolbar {
            if check.isSlow {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        Task { await store.run(check) }
                    } label: {
                        if isRunning {
                            ProgressView().controlSize(.small)
                        } else {
                            Label("Run Check", systemImage: "arrow.clockwise")
                                .labelStyle(.titleAndIcon)
                        }
                    }
                    .disabled(isRunning)
                }
            }
        }
    }

    private func verdictCard(_ result: CheckResult) -> some View {
        HStack(spacing: 16) {
            Image(systemName: result.status.symbol)
                .font(.largeTitle)
                .foregroundStyle(result.status.color)
            VStack(alignment: .leading, spacing: 4) {
                Text(result.status.label)
                    .font(.caption.weight(.semibold))
                    .textCase(.uppercase)
                    .foregroundStyle(result.status.color)
                Text(result.summary).font(.title3.bold())
                Text("Checked at \(result.ranAt.formatted(date: .omitted, time: .standard))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(WindowLayout.cardPadding)
        .background(
            result.status.color.opacity(0.10),
            in: RoundedRectangle(cornerRadius: WindowLayout.cardRadius, style: .continuous))
    }

    private var remedySection: some View {
        section("What to do") {
            Text(check.remedy)
            if let command = check.remedyCommand {
                HStack {
                    Text(command)
                        .font(.system(.callout, design: .monospaced))
                        .textSelection(.enabled)
                    Spacer()
                    Button("Copy") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(command, forType: .string)
                    }
                    .controlSize(.small)
                }
                .padding(12)
                .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
            }
        }
    }

    private func evidenceSection(_ result: CheckResult) -> some View {
        section("Details") {
            Text("$ \(check.command)")
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(.secondary)
            DisclosureGroup("Raw output") {
                Text(result.details.isEmpty ? "No output." : result.details)
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 10))
            }
        }
    }

    private func section<Content: View>(
        _ title: String, @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline)
            content()
        }
    }
}
