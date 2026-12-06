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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selection: ProcessSample.ID?

    private var selectedProcess: ProcessSample? {
        rows.first { $0.id == selection }
    }

    /// Returns nil for kernel and virtual processes, which have no file.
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
        .pageActions(
            scan: { Task { await store.refreshHealth() } },
            showInFinder: selectedProcess.flatMap(executablePath).map { path in
                { revealInFinder(path) }
            }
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
            ToolbarItem(placement: .primaryAction) {
                Menu("Fixes", systemImage: "wrench.and.screwdriver") {
                    Button("Relaunch Finder") { Task { await store.relaunch("Finder") } }
                    Button("Relaunch Dock") { Task { await store.relaunch("Dock") } }
                    Divider()
                    Button("Flush DNS…") { Task { await store.flushDNS() } }
                    if store.snapshot.pressure != .normal {
                        Button("Free memory…") { Task { await store.freeInactiveMemory() } }
                    }
                }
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
            metric(
                "Load", health.loadAverage, icon: "gauge.with.needle",
                help:
                    "How many tasks wanted the processor over the last 1, 5 and 15 minutes. Staying above the core count means the Mac is busy."
            )
            metric(
                "Memory pressure", health.pressure.label, icon: "memorychip",
                help:
                    "How hard macOS is working to find memory. Normal is fine; Warning or Critical means it is short."
            )
            metric(
                "Compressor", "\(health.compressorMB) MB", icon: "archivebox",
                help:
                    "Memory macOS has squeezed to make room. A large number means memory is tight.")
            metric(
                "Wired", "\(health.wiredMB) MB", icon: "lock.fill",
                help: "Memory the system keeps in RAM and can never move out.")
            metric(
                "Swap", "\(health.swapUsedMB) / \(health.swapTotalMB) MB",
                icon: "arrow.left.arrow.right",
                help:
                    "Memory pushed out to the disk, used of the space reserved. Heavy use slows the Mac down."
            )
            metric("Cores", "\(health.cpuCount)", icon: "cpu", help: "Processor cores available.")
            metric(
                "Page-ins", "\(health.pageInsPerSec)/s", icon: "bolt.fill",
                help:
                    "How often macOS reads memory back from the disk each second. Constantly high numbers mean it is short of memory."
            )
        }
        .padding(.horizontal, WindowLayout.pageInset)
        .padding(.vertical, WindowLayout.gap)
    }

    private func metric(_ title: String, _ value: String, icon: String, help: String)
        -> some View
    {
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
                    .animation(reduceMotion ? nil : .snappy, value: value)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .help(help)
        .accessibilityElement(children: .combine)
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
                Label {
                    Text(sample.cpu, format: .number.precision(.fractionLength(1)))
                } icon: {
                    Image(systemName: "flame").opacity(sample.cpu >= 40 ? 1 : 0)
                        .accessibilityHidden(sample.cpu < 40)
                }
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
            if let message = store.actionMessage {
                Text(message)
            }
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

#Preview("Health") {
    let store = HealthStore()
    store.snapshot.loadAverage = "2.1 1.9 1.7"
    store.snapshot.cpuCount = 8
    store.snapshot.compressorMB = 1_800
    store.snapshot.wiredMB = 1_600
    store.snapshot.swapTotalMB = 4_096
    store.snapshot.swapUsedMB = 2_300
    store.snapshot.pressure = .warning
    store.snapshot.suggestion = "Editor"
    store.snapshot.topCPU = [
        ProcessSample(id: 10, cpu: 62, rssKB: 900_000, name: "/Applications/Editor"),
        ProcessSample(id: 11, cpu: 18, rssKB: 200_000, name: "/usr/libexec/windowd"),
    ]
    store.snapshot.topMem = store.snapshot.topCPU
    store.pageInHistory = [0, 5, 30, 220, 80, 20, 10]

    return HealthView(store: store)
}
