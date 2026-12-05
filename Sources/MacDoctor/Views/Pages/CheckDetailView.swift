import AppKit
import MacDoctorCore
import SwiftUI

/// The page for one doctor check, with the verdict first, then what to do, then the evidence.
struct CheckDetailView: View {
    let store: ChecksStore
    let check: DoctorCheck

    private var result: CheckResult? { store.results.first { $0.id == check.id } }
    @State private var confirmThinning = false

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
                ScanningView(
                    icon: check.icon, title: check.title, message: check.about)
            }
        }
        .navigationTitle(check.title)
        .pageActions(
            scanTitle: "Run Check",
            scan: isRunning ? nil : { Task { await store.run(check) } }
        )
        // Quick checks refresh on open. A slow one runs again only when its answer is five minutes
        // old, so a fix made in the meantime shows up without waiting for every visit.
        .task(id: check.id) {
            let age = result.map { Date().timeIntervalSince($0.ranAt) } ?? .infinity

            if !check.isSlow || age > 300 {
                await store.run(check)
            }
        }
        .toolbar {
            ScanActivityItem(isActive: isRunning)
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
                .background(
                    .quaternary.opacity(0.5),
                    in: RoundedRectangle(cornerRadius: WindowLayout.cardRadius, style: .continuous))
            }

            if check.id == "snapshots" {
                let wording = RemovalWording(.delete, subject: "old local snapshots")

                Button(wording.button) { confirmThinning = true }
                    .removalStyle(.delete)
                    .removalDialog(
                        wording, isPresented: $confirmThinning,
                        details:
                            "Time Machine backups are not touched. macOS asks for your password.",
                        action: { Task { await store.thinSnapshots() } })

                if let message = store.thinMessage {
                    Text(message).font(.callout).foregroundStyle(.secondary)
                }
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
                    .background(
                        .quaternary.opacity(0.4),
                        in: RoundedRectangle(
                            cornerRadius: WindowLayout.cardRadius, style: .continuous))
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

#Preview("Check") {
    let store = ChecksStore()
    // A slow check is not run again within five minutes, so the page keeps the sample result.
    let check = DoctorChecks.all.first { $0.isSlow } ?? DoctorChecks.all[0]
    store.results = [
        CheckResult(
            id: check.id, title: check.title, icon: check.icon, section: check.section,
            status: .warn, summary: "Needs a look", details: "No output.")
    ]

    return CheckDetailView(store: store, check: check)
}
