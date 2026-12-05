import Foundation
import MacDoctorCore
import Observation

/// What the Overview page adds up, taken from the stores that already scan for their own pages.
@Observable
@MainActor
final class OverviewStore {
    /// One place the user can get space back from, linked to the page that removes it.
    struct SpaceRow: Identifiable {
        /// The page that removes it, or none when the row has its own button.
        let screen: MainScreen?
        let title: String
        let bytes: Int64
        let isMeasuring: Bool
        /// Whether the row adds to the total. Files the user made are shown but never promised.
        var isCounted = true

        var id: String { title }
    }

    private let clean: CleanStore
    private let downloads: DownloadsStore
    private let leftovers: LeftoversStore
    private let developer: DeveloperStore
    private let health: HealthStore
    let trash: TrashStore
    private let startup: StartupStore
    private let largeOld: LargeOldStore

    init(
        clean: CleanStore, downloads: DownloadsStore, leftovers: LeftoversStore,
        developer: DeveloperStore, trash: TrashStore, startup: StartupStore,
        largeOld: LargeOldStore, health: HealthStore
    ) {
        self.startup = startup
        self.largeOld = largeOld
        self.trash = trash
        self.clean = clean
        self.downloads = downloads
        self.leftovers = leftovers
        self.developer = developer
        self.health = health
    }

    var spaceRows: [SpaceRow] {
        [
            SpaceRow(
                screen: .clean, title: "Caches and logs",
                bytes: clean.targets.reduce(0) { $0 + $1.bytes },
                isMeasuring: clean.isScanning || clean.scannedAt == nil),
            SpaceRow(
                screen: .downloads, title: "Old downloads",
                bytes: downloads.rows.reduce(0) { $0 + $1.bytes },
                isMeasuring: downloads.isScanning || downloads.scannedAt == nil),
            SpaceRow(
                screen: .leftovers, title: "Leftovers of removed apps",
                bytes: leftovers.rows.reduce(0) { $0 + $1.bytes },
                isMeasuring: leftovers.isScanning || leftovers.scannedAt == nil),
            SpaceRow(
                screen: .developerData, title: "Developer data",
                bytes: developer.rows.filter(\.movesToTrash).reduce(0) { $0 + $1.bytes },
                isMeasuring: developer.isScanning || developer.scannedAt == nil),
            SpaceRow(
                screen: nil, title: "Trash", bytes: trash.bytes,
                isMeasuring: trash.isWorking || trash.scannedAt == nil),
            SpaceRow(
                screen: .largeOld, title: "Large and old files, your choice",
                bytes: largeOld.rows.reduce(0) { $0 + $1.bytes },
                isMeasuring: largeOld.isScanning || largeOld.scannedAt == nil, isCounted: false),
        ]
    }

    /// The sum is an upper bound, since cloned and sparse files can free less than their size.
    var spaceTotal: Int64 {
        spaceRows.filter(\.isCounted).reduce(0) { $0 + $1.bytes }
    }

    var isMeasuring: Bool {
        spaceRows.contains(where: \.isMeasuring)
    }

    /// Whether the first health sample has arrived, so an empty list means nothing is wrong.
    var hasHealthSample: Bool {
        health.snapshot.diskFreeFraction != nil
    }

    var causes: [SlowCause] {
        SlownessCauses.rank(
            SlownessInputs(
                health: health.snapshot,
                loginItemLoad: startup.items.compactMap { startup.usage[$0.id] }
                    .filter { $0.rssKB > 0 }))
    }

    /// Takes a reading when there is none or it is a minute old, since nothing samples health
    /// while the menu bar item is off and no live page is open.
    func refreshHealth() async {
        guard !hasHealthSample || Date().timeIntervalSince(health.lastUpdated) > 60 else {
            return
        }

        await health.refreshHealth()
    }

    /// Scans one source after another so a page that opens at launch never starts every walk at once.
    func measureSpace(force: Bool = false) async {
        if force || clean.scannedAt == nil {
            await clean.scan()
        }

        if force || downloads.scannedAt == nil {
            await downloads.scan()
        }

        if force || leftovers.scannedAt == nil {
            await leftovers.scan()
        }

        if force || developer.scannedAt == nil {
            await developer.scan()
        }

        if force || trash.scannedAt == nil {
            await trash.scan()
        }

        if force || largeOld.scannedAt == nil {
            await largeOld.scan()
        }
    }
}
