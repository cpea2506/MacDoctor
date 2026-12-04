import MacDoctorCore
import SwiftUI

struct MainWindowView: View {
    let model: SystemModel
    @State private var selection: SidebarItem? = .screen(.health)

    @ViewBuilder private var detailContent: some View {
        switch selection {
        case .screen(.disk):
            DiskView(model: model)
        case .screen(.clean):
            CleanView(model: model)
        case .screen(.apps):
            AppsView(model: model)
        case .screen(.leftovers):
            LeftoversView(model: model)
        case .screen(.wifi):
            WiFiNetworksView(model: model)
        case .screen(.downloads):
            DownloadsView(model: model)
        case .screen(.developerData):
            DeveloperDataView(model: model)
        case .screen(.networkServices):
            NetworkServicesView(model: model)
        case .screen(.systemLeftovers):
            SystemLeftoversView(model: model)
        case .screen(.startup):
            StartupView(model: model)
        case .screen(.doctors):
            ChecksOverviewView(model: model, open: { selection = .check($0) })
        case .permission(let service):
            PermissionListView(model: model, service: service)
        case .check(let id):
            if let check = DoctorChecks.all.first(where: { $0.id == id }) {
                CheckDetailView(model: model, check: check)
            }
        default:
            HealthView(model: model)
        }
    }

    var body: some View {
        NavigationSplitView {
            SidebarView(model: model, selection: $selection)
                .navigationSplitViewColumnWidth(min: 200, ideal: 230)
                .navigationTitle("MacDoctor")
        } detail: {
            // Stacked above the content, never over it, and only in the content column.
            VStack(spacing: 0) {
                if !model.hasFullDiskAccess {
                    FullAccessBanner(model: model)
                        .padding(.horizontal, WindowLayout.pageInset)
                        .padding(.vertical, 12)
                }
                // Only the Disk page needs the storage number up top.
                if selection == .screen(.disk), let storage = model.storage {
                    StorageBanner(storage: storage, open: { selection = .screen(.disk) })
                        .padding(.horizontal, WindowLayout.pageInset)
                        .padding(.vertical, 8)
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
                model.refreshStorage()
                try? await Task.sleep(for: .seconds(30))
            }
        }
        .background(HealthMonitor(model: model, isHealthSelected: selection == .screen(.health)))
    }
}
