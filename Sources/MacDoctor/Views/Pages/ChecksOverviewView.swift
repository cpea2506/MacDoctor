import MacDoctorCore
import SwiftUI

/// The overview that answers what space can be recovered and why the Mac feels slow, then
/// triages the checks with what needs attention first.
struct ChecksOverviewView: View {
    let overview: OverviewStore
    let store: ChecksStore
    let openPage: (MainScreen) -> Void
    let open: (String) -> Void
    @State private var confirmEmpty = false

    private var attention: [CheckResult] {
        store.results
            .filter { $0.status == .critical || $0.status == .warn }
            .sorted { ($0.status == .critical ? 0 : 1) < ($1.status == .critical ? 0 : 1) }
    }

    private func results(_ status: CheckStatus) -> [CheckResult] {
        store.results.filter { $0.status == status }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                spaceCard
                slowCard

                if store.results.isEmpty {
                    Label("Running checks…", systemImage: "stethoscope")
                        .foregroundStyle(.secondary)
                } else {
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
                    compactGroup("Not available", results(.skipped), symbol: CheckStatus.skipped)
                }
            }
            .padding(WindowLayout.pageInset)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Overview")
        .focusedSceneValue(
            \.pageActions,
            PageActions(
                scanTitle: "Run Checks",
                scan: store.isChecking ? nil : { Task { await store.runAll() } })
        )
        .task {
            async let sampled: Void = overview.refreshHealth()
            async let measured: Void = overview.measureSpace()

            if store.results.isEmpty {
                await store.runAll()
            }

            await sampled
            await measured
        }
        .toolbar {
            ScanActivityItem(isActive: store.isChecking || overview.isMeasuring)
        }
    }

    private var spaceCard: some View {
        group("Space you can get back") {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(overview.spaceRows) { row in
                    if let screen = row.screen {
                        Button {
                            openPage(screen)
                        } label: {
                            spaceLine(row)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    } else {
                        trashLine(row)
                    }
                }

                Divider()
                Text(
                    "Up to \(formatBytes(overview.spaceTotal))"
                        + (overview.isMeasuring ? " so far" : "")
                )
                .font(.headline).monospacedDigit()
            }
            .padding(WindowLayout.cardPadding)
            .background(
                .quaternary.opacity(0.5),
                in: RoundedRectangle(cornerRadius: WindowLayout.cardRadius, style: .continuous))
        }
    }

    private func spaceLine(_ row: OverviewStore.SpaceRow) -> some View {
        HStack {
            Text(row.title)
            Spacer()
            if row.isMeasuring && row.bytes == 0 {
                ProgressView().controlSize(.small)
            } else {
                Text(formatBytes(row.bytes)).monospacedDigit().foregroundStyle(.secondary)
            }
        }
    }

    private func trashLine(_ row: OverviewStore.SpaceRow) -> some View {
        let trash = overview.trash
        let wording = RemovalWording(
            .delete, subject: "everything in the Trash (\(formatBytes(trash.bytes)))")

        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                if trash.isDenied {
                    Text(row.title)
                    Spacer()
                    Text("Needs Full Disk Access").foregroundStyle(.secondary)
                } else {
                    spaceLine(row)
                    Button("Empty…") { confirmEmpty = true }
                        .disabled(trash.bytes == 0 || trash.isWorking)
                }
            }
            .removalDialog(
                wording, isPresented: $confirmEmpty,
                details: "",
                action: { Task { await trash.empty() } })

            if let message = trash.message {
                Text(message).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var slowCard: some View {
        group("Why it feels slow") {
            VStack(alignment: .leading, spacing: 12) {
                if overview.causes.isEmpty {
                    Label(
                        overview.hasHealthSample ? "Nothing is slowing this Mac" : "Checking…",
                        systemImage: overview.hasHealthSample ? "checkmark.circle" : "clock"
                    )
                    .foregroundStyle(.secondary)
                }

                ForEach(overview.causes) { cause in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(cause.title).font(.headline)
                        Text(cause.detail).font(.callout).foregroundStyle(.secondary)

                        if let screen = screen(for: cause.target) {
                            Button("Open \(screen.rawValue)") { openPage(screen) }
                                .buttonStyle(.link)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(WindowLayout.cardPadding)
            .background(
                .quaternary.opacity(0.5),
                in: RoundedRectangle(cornerRadius: WindowLayout.cardRadius, style: .continuous))
        }
    }

    private func screen(for target: SlowCause.Target) -> MainScreen? {
        switch target {
        case .diskSpace: .disk
        case .memory: .health
        case .startup: .startup
        case .none: nil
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

#Preview("Overview") {
    let model = SystemModel()
    model.clean.targets = [
        CleanTarget(
            path: URL(fileURLWithPath: "/Users/example/Library/Caches/org.example.Editor"),
            bytes: 1_800_000_000, kind: "App caches"),
        CleanTarget(
            path: URL(fileURLWithPath: "/Users/example/Library/Logs/Example"),
            bytes: 300_000_000, kind: "Logs"),
    ]
    model.clean.scannedAt = Date()
    model.downloads.rows = [
        DownloadItem(
            path: "/Users/example/Downloads/Installer.dmg", kind: .installers,
            bytes: 2_000_000_000, lastTouched: Date() - 17_000_000, lastOpened: nil)
    ]
    model.downloads.scannedAt = Date()
    model.leftovers.rows = [
        LeftoverItem(
            path: "/Users/example/Library/Application Support/org.example.Gone",
            bundleID: "org.example.Gone", kind: "Data", bytes: 250_000_000)
    ]
    model.leftovers.scannedAt = Date()
    model.developer.rows = [
        DeveloperItem(
            path: "/Users/example/Library/Developer/Xcode/DerivedData/Example-abc",
            kind: .buildFolders, bytes: 6_000_000_000, modified: nil, detail: "DerivedData")
    ]
    model.developer.scannedAt = Date()
    model.trash.bytes = 1_500_000_000
    model.trash.scannedAt = Date()
    model.largeOld.rows = [
        LargeFile(
            path: "/Users/example/Movies/old-capture.mov", bytes: 3_000_000_000,
            lastTouched: Date() - 43_000_000)
    ]
    model.largeOld.scannedAt = Date()
    model.health.snapshot.pressure = .warning
    model.health.snapshot.diskFreeFraction = 0.28
    model.health.lastUpdated = Date()
    model.checks.results = DoctorChecks.all.prefix(4).enumerated().map { index, check in
        CheckResult(
            id: check.id, title: check.title, icon: check.icon, section: check.section,
            status: index == 1 ? .warn : .ok, summary: index == 1 ? "3 outdated" : "All good",
            details: "")
    }

    return ChecksOverviewView(
        overview: model.overview, store: model.checks, openPage: { _ in }, open: { _ in })
}
