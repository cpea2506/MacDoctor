import MacDoctorCore
import SwiftUI

/// Triage, not a repeat of the check pages: what needs attention first, everything else compact.
struct ChecksOverviewView: View {
    let store: ChecksStore
    let open: (String) -> Void

    private var attention: [CheckResult] {
        store.results
            .filter { $0.status == .critical || $0.status == .warn }
            .sorted { ($0.status == .critical ? 0 : 1) < ($1.status == .critical ? 0 : 1) }
    }

    private func results(_ status: CheckStatus) -> [CheckResult] {
        store.results.filter { $0.status == status }
    }

    var body: some View {
        Group {
            if store.results.isEmpty {
                ScanPromptView(
                    icon: "stethoscope",
                    title: store.isChecking ? "Running checks…" : "System checkup",
                    message:
                        "System Integrity Protection, Homebrew, developer tools, disk health and uptime. Everything is read-only.",
                    isScanning: store.isChecking,
                    actionTitle: "Run Checks",
                    action: { Task { await store.runAll() } })
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 28) {
                        summaryCard
                        if !attention.isEmpty {
                            group("Needs attention") {
                                ForEach(attention) { result in
                                    CheckAttentionRow(
                                        result: result, remedy: remedy(for: result),
                                        open: { open(result.id) })
                                }
                            }
                        }
                        compactGroup("Passed", results(.ok), symbol: CheckStatus.ok)
                        compactGroup(
                            "Not available", results(.skipped), symbol: CheckStatus.skipped)
                    }
                    .padding(WindowLayout.pageInset)
                    .frame(maxWidth: 760, alignment: .leading)
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .navigationTitle("Overview")
        .focusedSceneValue(
            \.pageActions,
            PageActions(
                scanTitle: "Run Checks",
                scan: store.isChecking ? nil : { Task { await store.runAll() } })
        )
        .task {
            if store.results.isEmpty {
                await store.runAll()
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task { await store.runAll() }
                } label: {
                    if store.isChecking {
                        ProgressView().controlSize(.small)
                    } else {
                        Label("Run Checks", systemImage: "arrow.clockwise")
                            .labelStyle(.titleAndIcon)
                    }
                }
                .disabled(store.isChecking)
            }
        }
    }

    private func remedy(for result: CheckResult) -> String {
        DoctorChecks.all.first { $0.id == result.id }?.remedy ?? ""
    }

    private var summaryCard: some View {
        let worst: CheckStatus =
            results(.critical).isEmpty ? (results(.warn).isEmpty ? .ok : .warn) : .critical
        let title =
            attention.isEmpty
            ? "All clear"
            : "\(attention.count) of \(store.results.count) need attention"
        return HStack(spacing: 16) {
            Image(systemName: worst.symbol)
                .font(.largeTitle)
                .foregroundStyle(worst.color)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.title2.bold())
                if let ranAt = store.ranAt {
                    Text("Last run at \(ranAt.formatted(date: .omitted, time: .standard))")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            HStack(spacing: 18) {
                count(results(.ok).count, "passed", .ok)
                count(results(.warn).count, "warnings", .warn)
                count(results(.critical).count, "critical", .critical)
            }
        }
        .padding(WindowLayout.cardPadding)
        .background(
            worst.color.opacity(0.10),
            in: RoundedRectangle(cornerRadius: WindowLayout.cardRadius, style: .continuous))
    }

    private func count(_ number: Int, _ label: String, _ status: CheckStatus) -> some View {
        VStack(spacing: 2) {
            Text("\(number)").font(.title3.bold()).monospacedDigit()
                .foregroundStyle(number > 0 ? status.color : .secondary)
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
    }

    private func group<Content: View>(
        _ title: String, @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline)
            content()
        }
    }

    @ViewBuilder
    private func compactGroup(_ title: String, _ items: [CheckResult], symbol: CheckStatus)
        -> some View
    {
        if !items.isEmpty {
            group("\(title) (\(items.count))") {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 220), alignment: .leading)], spacing: 10
                ) {
                    ForEach(items) { result in
                        Button {
                            open(result.id)
                        } label: {
                            Label {
                                Text(result.title).lineLimit(1)
                            } icon: {
                                Image(systemName: symbol.symbol).foregroundStyle(symbol.color)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}
