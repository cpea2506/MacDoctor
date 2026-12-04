import MacDoctorCore
import SwiftUI

struct MainWindowView: View {
    let model: SystemModel
    @State private var selection: SidebarItem? = MainWindowView.launchSelection

    /// Release builds always open on Health. A debug build also reads MACDOCTOR_PAGE, so a script can
    /// open a page directly to photograph it: "disk", "wi-fi networks", "check:sip", "permission:kTCCServiceAccessibility".
    private static var launchSelection: SidebarItem {
        #if DEBUG
            if let page = ProcessInfo.processInfo.environment["MACDOCTOR_PAGE"]?.lowercased() {
                if page.hasPrefix("check:") {
                    return .check(String(page.dropFirst(6)))
                }
                if page.hasPrefix("permission:") {
                    let service = ProcessInfo.processInfo.environment["MACDOCTOR_PAGE"]!.dropFirst(
                        11)
                    return .permission(String(service))
                }
                if let screen = MainScreen.allCases.first(where: {
                    $0.rawValue.lowercased() == page
                }) {
                    return .screen(screen)
                }
            }
        #endif
        return .screen(.health)
    }

    @ViewBuilder private var detailContent: some View {
        switch selection {
        case .screen(.disk):
            DiskView(store: model.disk)
        case .screen(.clean):
            CleanView(store: model.clean)
        case .screen(.apps):
            AppsView(store: model.apps)
        case .screen(.leftovers):
            LeftoversView(store: model.leftovers)
        case .screen(.wifi):
            WiFiNetworksView(store: model.wifi)
        case .screen(.downloads):
            DownloadsView(store: model.downloads)
        case .screen(.developerData):
            DeveloperDataView(store: model.developer)
        case .screen(.networkServices):
            NetworkServicesView(store: model.network)
        case .screen(.systemLeftovers):
            SystemLeftoversView(store: model.systemLeftovers)
        case .screen(.startup):
            StartupView(store: model.startup)
        case .screen(.doctors):
            ChecksOverviewView(store: model.checks, open: { selection = .check($0) })
        case .permission(let service):
            PermissionListView(store: model.privacy, service: service)
        case .check(let id):
            if let check = DoctorChecks.all.first(where: { $0.id == id }) {
                CheckDetailView(store: model.checks, check: check)
            }
        default:
            HealthView(store: model.health)
        }
    }

    var body: some View {
        NavigationSplitView {
            SidebarView(model: model, selection: $selection)
                .navigationSplitViewColumnWidth(min: 220, ideal: 250)
                .navigationTitle("MacDoctor")
        } detail: {
            // Stacked above the content, never over it, and only in the content column.
            VStack(spacing: 0) {
                if !model.privacy.hasFullDiskAccess {
                    FullAccessBanner(store: model.privacy)
                        .padding(.horizontal, WindowLayout.pageInset)
                        .padding(.vertical, WindowLayout.gap)
                }
                // Only the Disk page needs the storage number up top.
                if selection == .screen(.disk), let storage = model.disk.storage {
                    StorageBanner(storage: storage, open: { selection = .screen(.disk) })
                        .padding(.horizontal, WindowLayout.pageInset)
                        .padding(.vertical, WindowLayout.gap)
                }
                detailContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            // Anchor to the top edge even when the page below is empty or short.
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .navigationSplitViewStyle(.balanced)
        .frame(minWidth: WindowLayout.minSize.width, minHeight: WindowLayout.minSize.height)
        .task {
            while !Task.isCancelled {
                model.disk.refreshStorage()
                try? await Task.sleep(for: .seconds(30))
            }
        }
        .background(HealthMonitor(model: model, isHealthSelected: selection == .screen(.health)))
    }
}
