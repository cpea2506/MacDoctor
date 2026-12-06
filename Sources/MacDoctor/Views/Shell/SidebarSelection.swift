import SwiftUI

enum MainScreen: String, CaseIterable, Identifiable {
    case health = "Health"
    case disk = "Disk"
    case clean = "Clean"
    case apps = "Apps"
    case leftovers = "Leftovers"
    case startup = "Startup"
    case downloads = "Downloads"
    case largeOld = "Large & Old"
    case developerData = "Developer Data"
    case tools = "Tools"
    case networkServices = "Network Services"
    case systemLeftovers = "System Leftovers"
    case maintenance = "Maintenance"
    case overview = "Overview"

    var id: String {
        rawValue
    }

    /// Whether the page lists places macOS keeps from apps without Full Disk Access, such as the
    /// Library and iPhone backups.
    var needsFullDiskAccess: Bool {
        switch self {
        case .disk, .clean, .leftovers, .developerData: true
        default: false
        }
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
        case .leftovers:
            return "tray.full"
        case .startup:
            return "power"
        case .downloads:
            return "arrow.down.circle"
        case .largeOld:
            return "externaldrive.badge.timemachine"
        case .developerData:
            return "wrench.and.screwdriver"
        case .tools:
            return "shippingbox"
        case .networkServices:
            return "network"
        case .systemLeftovers:
            return "gearshape.2"
        case .maintenance:
            return "wrench.adjustable"
        case .overview:
            return "stethoscope"
        }
    }
}

/// The goals the sidebar groups its pages under, so a page is found by what the user wants.
enum SidebarGroup: CaseIterable {
    case space
    case speed
    case staleData

    var title: String {
        switch self {
        case .space: "Space"
        case .speed: "Speed"
        case .staleData: "Stale Data"
        }
    }

    var screens: [MainScreen] {
        switch self {
        case .space: [.disk, .clean, .downloads, .largeOld, .developerData, .tools]
        case .speed: [.health, .startup, .apps, .maintenance]
        case .staleData: [.leftovers, .systemLeftovers, .networkServices]
        }
    }
}

/// The things the sidebar can select, a main screen, one doctor check or one permission list.
enum SidebarItem: Hashable {
    case screen(MainScreen)
    case check(String)
    case permission(String)
}
