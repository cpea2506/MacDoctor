import AppKit
import MacDoctorCore
import SwiftUI

/// Default and minimum window sizes; the window is user-resizable.
enum WindowLayout {
    static let size = CGSize(width: 1080, height: 740)
    static let minSize = CGSize(width: 860, height: 560)
}

@main
struct MacDoctorApp: App {
    init() {
        // Running from Xcode or `swift run` has no app bundle, so ask for a Dock icon and focus explicitly.
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate()
    }

    var body: some Scene {
        WindowGroup("MacDoctor") {
            ContentView()
        }
        .windowToolbarStyle(.unified)
        .windowResizability(.contentMinSize)
        .defaultSize(WindowLayout.size)
    }
}

enum Screen: String, CaseIterable, Identifiable {
    case health = "Health"
    case disk = "Disk"
    case clean = "Clean"
    case apps = "Apps"
    case startup = "Startup"
    case doctors = "Overview"

    var id: String {
        rawValue
    }

    var systemImage: String {
        switch self {
        case .health:
            return "waveform.path.ecg"
        case .disk:
            return "internaldrive"
        case .clean:
            return "trash"
        case .apps:
            return "square.grid.2x2"
        case .startup:
            return "power"
        case .doctors:
            return "stethoscope"
        }
    }
}

/// What the sidebar can select: a main screen, or one doctor check on its own page.
enum SidebarItem: Hashable {
    case screen(Screen)
    case check(String)
}

struct ContentView: View {
    @State private var doctor = Doctor()
    @State private var selection: SidebarItem? = .screen(.health)
    @Environment(\.scenePhase) private var scenePhase

    /// Poll only while the Health tab is on screen and the app is not hidden.
    private var isMonitoring: Bool {
        selection == .screen(.health) && scenePhase != .background
    }

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                Section("Monitor") {
                    sidebarRow(.health)
                    sidebarRow(.disk)
                    sidebarRow(.clean)
                }
                Section("Inventory") {
                    sidebarRow(.apps)
                    sidebarRow(.startup)
                }
                Section("Doctors") {
                    sidebarRow(.doctors)
                }
                ForEach(["Security", "Software", "Hardware"], id: \.self) { group in
                    Section(group) {
                        ForEach(DoctorChecks.all.filter { $0.section == group }, id: \.id) { check in
                            CheckSidebarRow(check: check, result: doctor.checks.first { $0.id == check.id })
                                .tag(SidebarItem.check(check.id))
                        }
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 230)
            .listStyle(.sidebar)
            .navigationTitle("MacDoctor")
        } detail: {
            Group {
                switch selection {
                case .screen(.disk):
                    DiskView(doctor: doctor)
                case .screen(.clean):
                    CleanView(doctor: doctor)
                case .screen(.apps):
                    AppsView(doctor: doctor)
                case .screen(.startup):
                    StartupView(doctor: doctor)
                case .screen(.doctors):
                    DoctorsView(doctor: doctor)
                case .check(let id):
                    if let check = DoctorChecks.all.first(where: { $0.id == id }) {
                        CheckDetailView(doctor: doctor, check: check)
                    }
                default:
                    HealthView(doctor: doctor)
                }
            }
            // Pinned to the top of the content column only, never over the sidebar.
            .safeAreaInset(edge: .top, spacing: 0) {
                if !doctor.hasFullDiskAccess {
                    FullAccessBanner(doctor: doctor)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                }
            }
        }
        .navigationSplitViewStyle(.balanced)
        .frame(minWidth: WindowLayout.minSize.width, minHeight: WindowLayout.minSize.height)
        .task(id: isMonitoring) {
            guard isMonitoring else {
                return
            }
            doctor.checkFullDiskAccess()
            while !Task.isCancelled {
                await doctor.refreshHealth()
                try? await Task.sleep(for: .seconds(doctor.refreshInterval))
            }
        }
        // Re-check after the user comes back from System Settings.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            doctor.checkFullDiskAccess()
        }
    }
}

private func sidebarRow(_ screen: Screen) -> some View {
    Label(screen.rawValue, systemImage: screen.systemImage).tag(SidebarItem.screen(screen))
}

/// Sidebar entry for one doctor check, with a status dot once it has run.
private struct CheckSidebarRow: View {
    let check: DoctorCheck
    let result: CheckResult?

    var body: some View {
        Label {
            HStack {
                Text(check.title).lineLimit(1)
                Spacer()
                if let result {
                    Circle().fill(result.status.color).frame(width: 8, height: 8)
                }
            }
        } icon: {
            Image(systemName: check.icon)
        }
    }
}
