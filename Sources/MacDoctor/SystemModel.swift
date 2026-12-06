/// The owner of one store per feature, so views take only the store they need.
@MainActor
final class SystemModel {
    let checks = ChecksStore()
    let disk = DiskStore()
    let clean = CleanStore()
    let apps = AppsStore()
    let startup = StartupStore()
    let leftovers = LeftoversStore()
    let systemLeftovers = SystemLeftoversStore()
    let developer = DeveloperStore()
    let downloads = DownloadsStore()
    let largeOld = LargeOldStore()
    let network = NetworkStore()
    let privacy = PrivacyStore()
    let health = HealthStore()
    let update = UpdateStore()
    let trash = TrashStore()
    let maintenance = MaintenanceStore()
    let overview: OverviewStore

    init() {
        overview = OverviewStore(
            clean: clean, downloads: downloads, leftovers: leftovers, developer: developer,
            trash: trash, startup: startup,
            largeOld: largeOld, health: health)
    }
}
