import MacDoctorCore
import SwiftUI

private enum TopMetric: String, CaseIterable, Identifiable {
    case cpu = "CPU"
    case memory = "Memory"

    var id: String {
        rawValue
    }
}

struct HealthView: View {
    let store: HealthStore
    @State private var sort: TopMetric = .cpu
    @State private var selection: ProcessSample.ID?

    private var selectedProcess: ProcessSample? {
        rows.first { $0.id == selection }
    }

    /// Where the program of a process lives. Kernel and virtual processes have no file.
    private func executablePath(_ sample: ProcessSample) -> String? {
        sample.name.hasPrefix("/") && FileManager.default.fileExists(atPath: sample.name)
            ? sample.name : nil
    }

    private var rows: [ProcessSample] {
        sort == .cpu ? store.snapshot.topCPU : store.snapshot.topMem
    }

    var body: some View {
        VStack(spacing: 0) {
            verdictStrip
            metricsStrip
            Divider()
            processTable
            statusBar
        }
        .navigationTitle("Health")
        .focusedSceneValue(
            \.pageActions,
            PageActions(
                scanTitle: "Refresh Now", scan: { Task { await store.refreshHealth() } },
                showInFinder: selectedProcess.flatMap(executablePath).map { path in
                    { revealInFinder(path) }
                })
        )
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Sort", selection: $sort) {
                    ForEach(TopMetric.allCases) { metric in
                        Text(metric.rawValue).tag(metric)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
        }
    }

    private var verdictStrip: some View {
        let health = store.snapshot
        return HStack(spacing: 18) {
            Image(
                systemName: health.verdict == .ok
                    ? "checkmark.seal.fill" : "exclamationmark.triangle.fill"
            )
            .font(.largeTitle)
            .foregroundStyle(health.verdict.color)

            VStack(alignment: .leading, spacing: 2) {
                Text(health.verdict == .ok ? "All Good" : "Needs Attention")
                    .font(.title3.bold())
                Text(health.verdictText)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                ForEach(health.slowdownNotes, id: \.self) { note in
                    StatusLabel(note, symbol: "exclamationmark.circle", tint: .orange)
                        .font(.callout)
                }
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 4) {
                Text("Page-ins · trend")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Sparkline(values: store.pageInHistory, tint: health.verdict.color)
                    .frame(width: 200, height: 34)
                    .accessibilityLabel("Page-in rate trend")
            }
        }
        .padding(WindowLayout.cardPadding)
        .background(
            health.verdict.color.opacity(0.10),
            in: RoundedRectangle(cornerRadius: WindowLayout.cardRadius, style: .continuous)
        )
        .padding(.horizontal, WindowLayout.pageInset)
        .padding(.top, WindowLayout.gap)
    }

    private var metricsStrip: some View {
        let health = store.snapshot
        return HStack(alignment: .top, spacing: 20) {
            metric("Load", health.loadAverage, icon: "gauge.with.needle")
            metric("Memory pressure", health.pressure.label, icon: "memorychip")
            metric("Compressor", "\(health.compressorMB) MB", icon: "archivebox")
            metric("Wired", "\(health.wiredMB) MB", icon: "lock.fill")
            metric(
                "Swap", "\(health.swapUsedMB) / \(health.swapTotalMB) MB",
                icon: "arrow.left.arrow.right")
            metric("Cores", "\(health.cpuCount)", icon: "cpu")
            metric("Page-ins", "\(health.pageInsPerSec)/s", icon: "bolt.fill")
        }
        .padding(.horizontal, WindowLayout.pageInset)
        .padding(.vertical, WindowLayout.gap)
    }

    private func metric(_ title: String, _ value: String, icon: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(width: 24, height: 24)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Text(value)
                    .font(.system(.callout, design: .rounded).weight(.semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .contentTransition(.numericText())
                    .animation(.snappy, value: value)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var processTable: some View {
        Table(rows, selection: $selection) {
            TableColumn("Process") { sample in
                HStack(spacing: 6) {
                    FileIconView(path: sample.name, size: 14)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(sample.shortName)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        if let note = ProcessNotes.note(for: sample.name) {
                            Text(note)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                }
            }
            TableColumn("% CPU") { sample in
                Text(String(format: "%.1f", sample.cpu))
                    .monospacedDigit()
                    .foregroundStyle(cpuColor(sample.cpu))
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .width(72)
            TableColumn("Memory") { sample in
                Text(sample.rssText)
                    .monospacedDigit()
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .width(96)
            TableColumn("PID") { sample in
                Text(String(sample.id))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .width(64)
        }
        .tableStyle(.inset(alternatesRowBackgrounds: true))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contextMenu(forSelectionType: ProcessSample.ID.self) { ids in
            if let sample = rows.first(where: { $0.id == ids.first }) {
                ShowInFinderButton(
                    path: sample.name)
            }
        }
    }

    private func cpuColor(_ cpu: Double) -> Color {
        switch cpu {
        case 80...:
            return .red
        case 40...:
            return .orange
        case 10...:
            return .primary
        default:
            return .secondary
        }
    }

    private var statusBar: some View {
        HStack(spacing: 16) {
            Text("Top 8 by \(sort.rawValue.lowercased())")
            Spacer()
            Text("Updated \(store.lastUpdated.formatted(date: .omitted, time: .standard))")
            RefreshIntervalPicker(store: store)
        }
        .font(.caption)
        .monospacedDigit()
        .foregroundStyle(.secondary)
        .glassBar()
    }
}

private struct RefreshIntervalPicker: View {
    @Bindable var store: HealthStore

    var body: some View {
        Picker("Refresh", selection: $store.refreshInterval) {
            Text("1s").tag(1.0)
            Text("2s").tag(2.0)
            Text("3s").tag(3.0)
            Text("5s").tag(5.0)
        }
        .pickerStyle(.menu)
        .labelsHidden()
        .fixedSize()
        .help("Automatic refresh interval")
    }
}
