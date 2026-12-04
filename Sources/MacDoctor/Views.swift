import AppKit
import MacDoctorCore
import SwiftUI

// MARK: - Appearance

extension Verdict {
    var color: Color {
        switch self {
        case .ok:
            return .green
        case .warn:
            return .orange
        case .critical:
            return .red
        }
    }
}

extension CheckStatus {
    var color: Color {
        switch self {
        case .ok:
            return .green
        case .warn:
            return .orange
        case .critical:
            return .red
        case .skipped:
            return .secondary
        }
    }
}

private enum TopMetric: String, CaseIterable, Identifiable {
    case cpu = "CPU"
    case memory = "Memory"

    var id: String {
        rawValue
    }
}

private enum DiskFilter: String, CaseIterable, Identifiable {
    case files = "Files"
    case folders = "Folders"
    case apps = "Apps"
    case deep = "Deep"

    var id: String {
        rawValue
    }
}

// MARK: - Health

struct HealthView: View {
    let doctor: Doctor
    @State private var sort: TopMetric = .cpu
    @State private var selection: ProcSample.ID?

    private var rows: [ProcSample] {
        sort == .cpu ? doctor.health.topCPU : doctor.health.topMem
    }

    var body: some View {
        VStack(spacing: 0) {
            verdictStrip
            metricsStrip
            Divider()
            processTable
            Divider()
            statusBar
        }
        .navigationTitle("Health")
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Sort", selection: $sort) {
                    ForEach(TopMetric.allCases) { metric in
                        Text(metric.rawValue).tag(metric)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 180)
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task { await doctor.refreshHealth() }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .keyboardShortcut("r")
                .help("Refresh now")
            }
        }
    }

    private var verdictStrip: some View {
        let health = doctor.health
        return HStack(spacing: 16) {
            Image(systemName: health.verdict == .ok ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 30))
                .foregroundStyle(health.verdict.color)

            VStack(alignment: .leading, spacing: 2) {
                Text(health.verdict == .ok ? "All Good" : "Needs Attention")
                    .font(.title3.bold())
                Text(health.verdictText)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 4) {
                Text("Page-ins · trend")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Sparkline(values: doctor.pageInHistory, tint: health.verdict.color)
                    .frame(width: 200, height: 34)
                    .accessibilityLabel("Page-in rate trend")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(health.verdict.color.opacity(0.10), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .padding(.horizontal, 20)
        .padding(.top, 16)
    }

    private var metricsStrip: some View {
        let health = doctor.health
        return HStack(alignment: .top, spacing: 12) {
            metric("Load", health.loadAverage, icon: "gauge.with.needle")
            metric("Free RAM", "\(health.freeMB) MB", icon: "memorychip")
            metric("Compressor", "\(health.compressorMB) MB", icon: "archivebox")
            metric("Wired", "\(health.wiredMB) MB", icon: "lock.fill")
            metric(
                "Swap", "\(health.swapUsedMB) / \(health.swapTotalMB) MB", icon: "arrow.left.arrow.right")
            metric("Cores", "\(health.cpuCount)", icon: "cpu")
            metric("Page-ins", "\(health.pageInsPerSec)/s", icon: "bolt.fill")
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .padding(.bottom, 14)
    }

    private func metric(_ title: String, _ value: String, icon: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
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
                    FileIcon(path: sample.name, size: 14)
                    Text(sample.shortName)
                        .lineLimit(1)
                        .truncationMode(.middle)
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
            Text("Updated \(doctor.lastUpdated.formatted(date: .omitted, time: .standard))")
            IntervalMenu(doctor: doctor)
        }
        .font(.caption)
        .monospacedDigit()
        .foregroundStyle(.secondary)
        .padding(.horizontal, 20)
        .padding(.vertical, 6)
        .background(.bar)
    }
}

private struct IntervalMenu: View {
    @Bindable var doctor: Doctor

    var body: some View {
        Picker("Refresh", selection: $doctor.refreshInterval) {
            Text("1s").tag(1.0)
            Text("2s").tag(2.0)
            Text("3s").tag(3.0)
            Text("5s").tag(5.0)
        }
        .pickerStyle(.menu)
        .labelsHidden()
        .frame(width: 64)
        .help("Automatic refresh interval")
    }
}

// MARK: - Disk

struct DiskView: View {
    let doctor: Doctor
    @State private var filter: DiskFilter = .files
    @State private var selection: DiskItem.ID?

    private var isScanning: Bool {
        filter == .deep ? doctor.isDeepScanning : doctor.isBusy
    }

    private var tableItems: [DiskItem] {
        switch filter {
        case .files:
            return doctor.disk?.bigFiles ?? []
        case .folders:
            return doctor.disk?.homeFolders ?? []
        case .apps:
            return doctor.disk?.apps ?? []
        case .deep:
            return doctor.deepFolders
        }
    }

    private var showsTable: Bool {
        filter == .deep ? !doctor.deepFolders.isEmpty : doctor.disk != nil
    }

    var body: some View {
        VStack(spacing: 0) {
            if let disk = doctor.disk {
                storageHeader(disk)
                Divider()
            }

            if showsTable {
                table
                Divider()
                footer
            } else {
                placeholder
            }
        }
        .navigationTitle("Disk")
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Show", selection: $filter) {
                    ForEach(DiskFilter.allCases) { filter in
                        Text(filter.rawValue).tag(filter)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 320)
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task { await scan() }
                } label: {
                    if isScanning {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Label("Scan", systemImage: "arrow.clockwise")
                    }
                }
                .disabled(isScanning)
                .help(filter == .deep ? "Deep analyze disk usage" : "Rescan disk usage")
            }
        }
    }

    private var table: some View {
        Table(tableItems, selection: $selection) {
            TableColumn("Name") { item in
                HStack(spacing: 6) {
                    FileIcon(path: item.path, size: 14)
                    Text(item.path)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            TableColumn("Size") { item in
                Text(item.sizeText)
                    .monospacedDigit()
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .width(100)
        }
        .tableStyle(.inset(alternatesRowBackgrounds: true))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contextMenu(forSelectionType: DiskItem.ID.self) { ids in
            Button("Show in Finder") {
                reveal(ids)
            }
        } primaryAction: { ids in
            reveal(ids)
        }
    }

    @ViewBuilder private var placeholder: some View {
        if isScanning {
            ScanPlaceholder(
                icon: "internaldrive",
                title: "Scanning…",
                message: "Reading folders and looking for the biggest files.",
                isScanning: true,
                actionTitle: "Scan Now",
                action: {}
            )
        } else {
            ScanPlaceholder(
                icon: filter == .deep ? "sparkle.magnifyingglass" : "internaldrive",
                title: filter == .deep ? "Deep analysis" : "No scan yet",
                message: filter == .deep
                    ? "Looks inside your home folder and Library to find where space really goes."
                    : "Reads volume usage, the largest home folders, big files, and installed apps.",
                isScanning: false,
                actionTitle: filter == .deep ? "Deep Analyze" : "Scan Now",
                action: { Task { await scan() } }
            )
        }
    }

    private func scan() async {
        if filter == .deep {
            await doctor.deepAnalyze()
        } else {
            await doctor.refreshDisk()
        }
    }

    private func reveal(_ ids: Set<DiskItem.ID>) {
        guard let id = ids.first, let item = tableItems.first(where: { $0.id == id }) else {
            return
        }
        revealInFinder(item.path)
    }

    private func storageHeader(_ disk: DiskReport) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(formatBytes(disk.freeBytes)) available")
                    .font(.title2.bold())
                Spacer()
                Text("\(formatBytes(disk.usedBytes)) used of \(formatBytes(disk.totalBytes))")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            ProgressView(value: disk.usedFraction)
                .progressViewStyle(.linear)
                .tint(disk.usedFraction > 0.85 ? .red : .accentColor)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    private var footer: some View {
        let label: String
        switch filter {
        case .files:
            label = "files over 1 GB"
        case .folders:
            label = "home folders"
        case .apps:
            label = "apps"
        case .deep:
            label = "deep folders"
        }
        let scanned = filter == .deep ? doctor.deepScannedAt : doctor.diskScannedAt
        return HStack(spacing: 16) {
            Text("\(tableItems.count) \(label)")
            Text("Double-click to show in Finder")
            Spacer()
            if let scanned {
                Text("Scanned \(scanned.formatted(date: .omitted, time: .standard))")
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 20)
        .padding(.vertical, 6)
        .background(.bar)
    }
}

// MARK: - Clean

struct CleanView: View {
    let doctor: Doctor
    @State private var showConfirm = false
    @State private var selection: CleanTarget.ID?

    var body: some View {
        VStack(spacing: 0) {
            if doctor.cleanTargets.isEmpty {
                emptyState
            } else {
                Table(doctor.cleanTargets, selection: $selection) {
                    TableColumn("Target") { target in
                        HStack(spacing: 6) {
                            FileIcon(path: target.path.path, size: 14)
                            Text(target.path.path)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                    }
                    TableColumn("Size") { target in
                        Text(target.sizeText)
                            .monospacedDigit()
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    .width(100)
                }
                .tableStyle(.inset(alternatesRowBackgrounds: true))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contextMenu(forSelectionType: CleanTarget.ID.self) { ids in
                    Button("Show in Finder") {
                        reveal(ids)
                    }
                } primaryAction: { ids in
                    reveal(ids)
                }
            }
            Divider()
            footer
        }
        .navigationTitle("Clean")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    Task { await doctor.scanClean() }
                } label: {
                    if doctor.isBusy {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Label("Scan", systemImage: "arrow.clockwise")
                    }
                }
                .disabled(doctor.isBusy)

                Button(role: .destructive) {
                    showConfirm = true
                } label: {
                    Label("Clean", systemImage: "trash")
                }
                .disabled(doctor.cleanTargets.isEmpty || doctor.isBusy)
            }
        }
        .confirmationDialog(
            "Delete \(doctor.cleanTargets.count) items (\(formatBytes(doctor.cleanTargets.reduce(0) { $0 + $1.bytes })))?",
            isPresented: $showConfirm,
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                Task { await doctor.clean() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(
                "Logs, Discord and Slack caches (logins kept), and the aerial wallpaper cache. Apps rebuild them as needed."
            )
        }
    }

    @ViewBuilder private var emptyState: some View {
        if doctor.isBusy {
            ScanPlaceholder(
                icon: "trash",
                title: "Scanning…",
                message: "Measuring logs, app caches, and the aerial wallpaper cache.",
                isScanning: true,
                actionTitle: "Scan Now",
                action: {}
            )
        } else if doctor.cleanScannedAt == nil {
            ScanPlaceholder(
                icon: "trash",
                title: "No scan yet",
                message: "Finds logs, Discord and Slack caches (logins kept), and the aerial wallpaper cache.",
                isScanning: false,
                actionTitle: "Scan Now",
                action: { Task { await doctor.scanClean() } }
            )
        } else {
            ContentUnavailableView("Nothing to clean", systemImage: "checkmark.seal")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func reveal(_ ids: Set<CleanTarget.ID>) {
        guard let id = ids.first, let target = doctor.cleanTargets.first(where: { $0.id == id }) else {
            return
        }
        revealInFinder(target.path.path)
    }

    private var footer: some View {
        HStack(spacing: 16) {
            Text("\(doctor.cleanTargets.count) targets")
            if !doctor.cleanTargets.isEmpty {
                Text("Double-click to show in Finder")
            }
            Spacer()
            if let freed = doctor.lastFreedMB {
                Label("Freed \(freed) MB", systemImage: "sparkles")
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 20)
        .padding(.vertical, 6)
        .background(.bar)
    }
}

// MARK: - Apps

private enum AppFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case unused = "Unused 90d+"
    case intel = "Intel"

    var id: String { rawValue }
}

struct AppsView: View {
    let doctor: Doctor
    @State private var filter: AppFilter = .all
    @State private var selection: AppInfo.ID?
    @State private var sortOrder = [KeyPathComparator(\AppInfo.bytes, order: .reverse)]

    private var items: [AppInfo] {
        switch filter {
        case .all:
            return doctor.apps.sorted(using: sortOrder)
        case .unused:
            return doctor.apps.filter { $0.isUnused() }.sorted(using: sortOrder)
        case .intel:
            return doctor.apps.filter { $0.arch == .intel }.sorted(using: sortOrder)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            if doctor.apps.isEmpty {
                ScanPlaceholder(
                    icon: "square.grid.2x2",
                    title: doctor.isScanningApps ? "Scanning apps…" : "App analysis",
                    message: "Lists every installed and built-in app with size, source, chip support and last use.",
                    isScanning: doctor.isScanningApps,
                    actionTitle: "Scan Apps",
                    action: { Task { await doctor.scanApps() } }
                )
            } else {
                Table(items, selection: $selection, sortOrder: $sortOrder) {
                    TableColumn("App", value: \.name) { app in
                        HStack(spacing: 6) {
                            FileIcon(path: app.path, size: 16)
                            Text(app.name).lineLimit(1)
                        }
                    }
                    TableColumn("Version", value: \.version) { Text($0.version).foregroundStyle(.secondary) }.width(80)
                    TableColumn("Source", value: \.sourceName) { Text($0.source.rawValue) }.width(80)
                    TableColumn("Chip", value: \.archName) { app in
                        Text(app.arch.rawValue).foregroundStyle(app.arch == .intel ? .orange : .primary)
                    }
                    .width(100)
                    TableColumn("Last Used", value: \.lastUsedSort) { app in
                        Text(app.lastUsed?.formatted(.relative(presentation: .named)) ?? "Never")
                            .foregroundStyle(app.isUnused() ? .orange : .secondary)
                    }
                    .width(110)
                    TableColumn("Size", value: \.bytes) { app in
                        Text(formatBytes(app.bytes)).monospacedDigit().frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    .width(90)
                }
                .tableStyle(.inset(alternatesRowBackgrounds: true))
                .contextMenu(forSelectionType: AppInfo.ID.self) { ids in
                    Button("Show in Finder") { ids.first.map(revealInFinder) }
                } primaryAction: { ids in
                    if let path = ids.first { revealInFinder(path) }
                }
                Divider()
                HStack(spacing: 16) {
                    Text("\(doctor.apps.count) apps · \(formatBytes(doctor.apps.reduce(0) { $0 + $1.bytes }))")
                    Text("\(doctor.apps.filter { $0.isUnused() }.count) unused 90d+")
                    Text("\(doctor.apps.filter { $0.arch == .intel }.count) Intel-only")
                    Spacer()
                    Text("Double-click to show in Finder")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 20)
                .padding(.vertical, 6)
                .background(.bar)
            }
        }
        .navigationTitle("Apps")
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Show", selection: $filter) {
                    ForEach(AppFilter.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 300)
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task { await doctor.scanApps() }
                } label: {
                    if doctor.isScanningApps {
                        ProgressView().controlSize(.small)
                    } else {
                        Label("Scan", systemImage: "arrow.clockwise")
                    }
                }
                .disabled(doctor.isScanningApps)
            }
        }
    }
}

// MARK: - Startup

struct StartupView: View {
    let doctor: Doctor
    @State private var selection: StartupItem.ID?
    @State private var pendingRemoval: StartupItem?

    private var selected: StartupItem? {
        doctor.startup.first { $0.id == selection }
    }

    var body: some View {
        VStack(spacing: 0) {
            if doctor.startupScannedAt == nil {
                ScanPlaceholder(
                    icon: "power",
                    title: "Startup items",
                    message: "Launch agents and daemons that start at login or boot. Broken ones are flagged.",
                    isScanning: false,
                    actionTitle: "Scan Startup Items",
                    action: { Task { await doctor.scanStartup() } }
                )
            } else {
                Table(doctor.startup, selection: $selection) {
                    TableColumn("Item") { item in
                        VStack(alignment: .leading) {
                            Text(item.label).lineLimit(1)
                            Text(item.program).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                .truncationMode(.middle)
                        }
                    }
                    TableColumn("Scope") { Text($0.scope) }.width(100)
                    TableColumn("Status") { item in
                        Text(item.status.rawValue)
                            .foregroundStyle(item.status == .missing ? .orange : .secondary)
                    }
                    .width(120)
                }
                .tableStyle(.inset(alternatesRowBackgrounds: true))
                .contextMenu(forSelectionType: StartupItem.ID.self) { ids in
                    if let item = doctor.startup.first(where: { $0.id == ids.first }) {
                        if item.scope != "Login Item" {
                            Button("Show in Finder") { revealInFinder(item.path) }
                        }
                        Button("Remove…", role: .destructive) { pendingRemoval = item }
                    }
                }
                Divider()
                let broken = doctor.startup.filter { $0.status == .missing }.count
                HStack {
                    Text("\(doctor.startup.count) items · \(broken) with a missing program")
                    Spacer()
                    if selected?.needsAdmin == true {
                        Text("System-wide: removing asks for your administrator password.")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 20)
                .padding(.vertical, 6)
                .background(.bar)
            }
        }
        .navigationTitle("Startup")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(role: .destructive) {
                    pendingRemoval = selected
                } label: {
                    Label("Remove", systemImage: "minus.circle")
                }
                .disabled(selected == nil)
                .help("Remove the selected startup item")
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task { await doctor.scanStartup() }
                } label: {
                    Label("Scan", systemImage: "arrow.clockwise")
                }
            }
        }
        .confirmationDialog(
            "Remove \(pendingRemoval?.label ?? "item")?",
            isPresented: Binding(get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } }),
            titleVisibility: .visible,
            presenting: pendingRemoval
        ) { item in
            Button("Remove", role: .destructive) {
                Task { await doctor.removeStartupItem(item) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { item in
            Text(
                item.scope == "Login Item"
                    ? "It will no longer open when you log in."
                    : item.needsAdmin
                        ? "System-wide item. macOS will ask for your administrator password. The plist moves to the Trash."
                        : "It is unloaded now and its plist moves to the Trash, so you can put it back.")
        }
    }
}

// MARK: - Doctors

struct DoctorsView: View {
    let doctor: Doctor

    private var sections: [String] {
        ["Security", "Software", "Hardware"]
    }

    var body: some View {
        Group {
            if doctor.checks.isEmpty {
                ScanPlaceholder(
                    icon: "stethoscope",
                    title: doctor.isChecking ? "Running checks…" : "System checkup",
                    message:
                        "Security, Homebrew, updates, battery, disk health and backups. Everything is read-only.",
                    isScanning: doctor.isChecking,
                    actionTitle: "Run Checks",
                    action: { Task { await doctor.runChecks() } }
                )
            } else {
                List {
                    ForEach(sections, id: \.self) { section in
                        Section(section) {
                            ForEach(doctor.checks.filter { $0.section == section }) { CheckRow(result: $0) }
                        }
                    }
                }
            }
        }
        .navigationTitle("Doctors")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task { await doctor.runChecks() }
                } label: {
                    if doctor.isChecking {
                        ProgressView().controlSize(.small)
                    } else {
                        Label("Run Checks", systemImage: "arrow.clockwise")
                    }
                }
                .disabled(doctor.isChecking)
            }
        }
    }
}

struct CheckDetailView: View {
    let doctor: Doctor
    let check: DoctorCheck

    private var result: CheckResult? { doctor.checks.first { $0.id == check.id } }
    private var isRunning: Bool { doctor.runningChecks.contains(check.id) || doctor.isChecking }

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
                Text("$ \(check.command)").font(.system(.caption, design: .monospaced)).foregroundStyle(.secondary)
                ScrollView {
                    Text(result.details.isEmpty ? "No output." : result.details)
                        .font(.system(.callout, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                }
                .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            } else {
                ScanPlaceholder(
                    icon: check.icon, title: check.title, message: check.about, isScanning: isRunning,
                    actionTitle: "Run Check", action: { Task { await doctor.runCheck(check) } })
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .navigationTitle(check.title)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task { await doctor.runCheck(check) }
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

private struct CheckRow: View {
    let result: CheckResult

    private var symbol: (name: String, color: Color) {
        switch result.status {
        case .ok:
            return ("checkmark.circle.fill", .green)
        case .warn:
            return ("exclamationmark.triangle.fill", .orange)
        case .critical:
            return ("xmark.octagon.fill", .red)
        case .skipped:
            return ("minus.circle", .secondary)
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol.name)
                .foregroundStyle(symbol.color)
                .accessibilityLabel(String(describing: result.status))
            Label(result.title, systemImage: result.icon)
            Spacer()
            Text(result.summary)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }

    var body: some View {
        if result.details.isEmpty || result.status == .skipped {
            header
        } else {
            DisclosureGroup {
                Text(result.details)
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } label: {
                header
            }
        }
    }
}

// MARK: - Full Disk Access

struct FullAccessBanner: View {
    let doctor: Doctor

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "lock.shield.fill")
                .font(.title2)
                .foregroundStyle(.orange)

            VStack(alignment: .leading, spacing: 2) {
                Text("Full Disk Access")
                    .font(.headline)
                Text("Grant access so the app can scan and clean the whole disk.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button("Open Settings") {
                doctor.requestFullDiskAccess()
            }
            Button("Recheck") {
                doctor.checkFullDiskAccess()
            }
        }
        .padding(14)
        .glassEffect(.regular.tint(.orange.opacity(0.25)), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

// MARK: - Placeholder

/// Shown instead of an empty table until the person explicitly runs a scan.
struct ScanPlaceholder: View {
    let icon: String
    let title: String
    let message: String
    let isScanning: Bool
    let actionTitle: String
    let action: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: icon)
                .symbolEffect(.pulse, isActive: isScanning)
        } description: {
            Text(message)
        } actions: {
            if isScanning {
                ProgressView()
                    .controlSize(.small)
            } else {
                Button(actionTitle, action: action)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
            }
        }
    }
}

// MARK: - Icons

/// Opens Finder at the item so its real location is visible.
func revealInFinder(_ path: String) {
    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
}

/// Small filled line chart for a short history of numbers, oldest on the left.
struct Sparkline: View {
    let values: [Double]
    let tint: Color

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let peak = max(values.max() ?? 0, 1)
            let points = values.enumerated().map { index, value in
                CGPoint(
                    x: size.width * CGFloat(index) / CGFloat(max(values.count - 1, 1)),
                    y: size.height - size.height * CGFloat(value / peak)
                )
            }

            ZStack {
                Path { path in
                    guard let first = points.first, let last = points.last else {
                        return
                    }
                    path.move(to: CGPoint(x: first.x, y: size.height))
                    path.addLine(to: first)
                    for point in points.dropFirst() {
                        path.addLine(to: point)
                    }
                    path.addLine(to: CGPoint(x: last.x, y: size.height))
                    path.closeSubpath()
                }
                .fill(
                    LinearGradient(
                        colors: [tint.opacity(0.35), tint.opacity(0.02)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

                Path { path in
                    guard let first = points.first else {
                        return
                    }
                    path.move(to: first)
                    for point in points.dropFirst() {
                        path.addLine(to: point)
                    }
                }
                .stroke(tint, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
            }
            .animation(.easeOut(duration: 0.25), value: values)
        }
    }
}

/// Real Finder icon for a path, with a generic document fallback.
struct FileIcon: View {
    let path: String
    var size: CGFloat = 16

    var body: some View {
        Image(nsImage: IconCache.shared.icon(for: path))
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
    }
}

/// Avoids a LaunchServices icon lookup for every row on every refresh.
@MainActor
private final class IconCache {
    static let shared = IconCache()

    private var images: [String: NSImage] = [:]

    func icon(for path: String) -> NSImage {
        if let image = images[path] {
            return image
        }
        if images.count > 400 {
            images.removeAll()
        }
        let image = Self.rasterized(NSWorkspace.shared.icon(forFile: path))
        images[path] = image
        return image
    }

    /// NSWorkspace icons draw lazily and can blink when the app is re-activated. A fixed bitmap never does.
    private static func rasterized(_ icon: NSImage, points: CGFloat = 32) -> NSImage {
        let pixels = Int(points * 2)
        guard
            let rep = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
                hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
            let context = NSGraphicsContext(bitmapImageRep: rep)
        else {
            return icon
        }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        icon.draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels))
        NSGraphicsContext.restoreGraphicsState()
        let result = NSImage(size: NSSize(width: points, height: points))
        result.addRepresentation(rep)
        return result
    }
}
