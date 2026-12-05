/// One store per feature. Views take the store they need; this only owns them.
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
    let network = NetworkStore()
    let privacy = PrivacyStore()
    let health = HealthStore()
    let update = UpdateStore()
}
