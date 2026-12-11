import AppKit
import MacDoctorCore
import Observation

/// Old Xcode and device data for review, where iPhone backups are only listed and never removed.
@Observable
@MainActor
final class DeveloperStore {
    var rows: [DeveloperItem] = []
    var scannedAt: Date?
    var isScanning = false
    var message: String?

    var unavailableSimulators = 0
    /// Simulator system images nothing needs, so the newest and recently used ones are left out.
    var unusedRuntimes: [SimulatorRuntime] = []
    /// Whether Homebrew is installed, and what it says it can remove, read with dry runs.
    var brewInstalled = false
    var brewUnneeded: [String] = []
    var brewCleanupBytes: Int64 = 0
    /// How far Docker could be asked, and what it could give back.
    var dockerState = DockerState.missing
    var dockerBuildCache: Int64 = 0
    var dockerDanglingImages: Int64 = 0
    var toolsScannedAt: Date?
    var isScanningTools = false
    /// The tools still being asked, so each card can show its own progress.
    var loadingTools = Set(Tool.allCases)

    enum Tool: CaseIterable {
        case xcode, docker, brew
    }
    var toolsMessage: String?

    /// Whether Docker is installed and whether it answered, since it is never started.
    enum DockerState {
        case missing
        case stopped
        case running
    }

    /// What a walk of the developer folders found, before any size is measured.
    private struct DeveloperGather: Sendable {
        var xcode: [(url: URL, kind: DeveloperDataKind, modified: Date?)] = []
        var builds: [BuildFolder] = []
        var packageCaches: [(url: URL, tool: String)] = []
        var backups: [(url: URL, name: String, date: Date?)] = []
    }

    nonisolated private static let projectFolders = [
        "Projects", "Code", "dev", "src", "Sites", "GitHub", "Workspace", "Repos", "Development",
        "www",
    ]

    func scan() async {
        guard !isScanning else {
            return
        }

        isScanning = true
        defer { isScanning = false }

        // The folder walk is blocking and project folders can be large, so keep it off the main
        // thread.
        let gathered = await Task.detached { Self.gatherDeveloperData() }.value
        var items: [DeveloperItem] = []

        for entry in gathered.xcode {
            items.append(
                DeveloperItem(
                    path: entry.url.path, kind: entry.kind,
                    bytes: (await FileSize.of(entry.url) ?? 0),
                    modified: entry.modified,
                    detail: entry.url.deletingLastPathComponent().lastPathComponent))
        }

        // A project a running process works in, such as a dev server, is in use, so leave it alone.
        let lsof = await CommandRunner.run(
            "/usr/sbin/lsof", ["-a", "-d", "cwd", "-Fn"], timeout: 20)
        let busy = ProjectArtifacts.workingDirectories(fromLsof: lsof)

        for folder in gathered.builds
        where !ProjectArtifacts.isInUse(folder, workingDirectories: busy) {
            items.append(
                DeveloperItem(
                    path: folder.url.path, kind: .buildFolders,
                    bytes: (await FileSize.of(folder.url) ?? 0), modified: folder.lastActivity,
                    detail: "\(folder.label) in \(folder.project.lastPathComponent)"))
        }

        for cache in gathered.packageCaches {
            items.append(
                DeveloperItem(
                    path: cache.url.path, kind: .packageCaches,
                    bytes: (await FileSize.of(cache.url) ?? 0), modified: nil, detail: cache.tool))
        }

        for backup in gathered.backups {
            items.append(
                DeveloperItem(
                    path: backup.url.path, kind: .backups,
                    bytes: (await FileSize.of(backup.url) ?? 0),
                    modified: backup.date, detail: backup.name))
        }

        rows = items.sorted { $0.bytes > $1.bytes }
        scannedAt = Date()
    }

    /// Reads what the tools could remove, apart from the folder scan since it asks several
    /// programs and takes longer.
    func scanTools() async {
        guard !isScanningTools else {
            return
        }

        isScanningTools = true
        loadingTools = Set(Tool.allCases)
        defer { isScanningTools = false }

        // Each read clears its own tool when it ends, so a card appears as soon as its tool answers.
        async let xcode: Void = readXcode()
        async let docker: Void = readDocker()
        async let brew: Void = readBrew()
        _ = await (xcode, docker, brew)
        toolsScannedAt = Date()
    }

    private func readXcode() async {
        defer { loadingTools.remove(.xcode) }

        // xcrun without developer tools would pop up an install dialog, so ask xcode-select first.
        let selected = await CommandRunner.run("/usr/bin/xcode-select", ["-p"], timeout: 10)

        if selected.hasPrefix("/") {
            let output = await CommandRunner.run(
                "/usr/bin/xcrun", ["simctl", "list", "devices", "unavailable"], timeout: 30)
            unavailableSimulators = DeveloperData.unavailableSimulatorCount(fromSimctl: output)
            let runtimes = await CommandRunner.run(
                "/usr/bin/xcrun", ["simctl", "runtime", "list", "-j"], timeout: 30)
            unusedRuntimes = SimulatorRuntimes.unused(SimulatorRuntimes.parse(json: runtimes))
        } else {
            unavailableSimulators = 0
            unusedRuntimes = []
        }
    }

    /// What Docker can prune without touching a container or a volume.
    enum DockerPrune {
        case buildCache
        case images

        var arguments: [String] {
            switch self {
            case .buildCache: ["builder", "prune", "-f"]
            case .images: ["image", "prune", "-f"]
            }
        }

        var subject: String {
            switch self {
            case .buildCache: "the Docker build cache"
            case .images: "dangling Docker images"
            }
        }
    }

    /// Finds the docker command without starting anything, because asking Docker Desktop to start
    /// would take a minute and use memory.
    nonisolated private static func dockerPath() -> String? {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let candidates = [
            "/usr/local/bin/docker", "/opt/homebrew/bin/docker", "\(home)/.docker/bin/docker",
            "/Applications/Docker.app/Contents/Resources/bin/docker",
        ]

        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    /// Finds what `brew autoremove` and `brew cleanup` would take, using their dry runs.
    func readBrew() async {
        defer { loadingTools.remove(.brew) }

        brewUnneeded = []
        brewCleanupBytes = 0

        guard
            let brew = HomebrewCleanup.brewPaths.first(where: {
                FileManager.default.isExecutableFile(atPath: $0)
            })
        else {
            brewInstalled = false

            return
        }

        brewInstalled = true

        let environment = HomebrewEnvironment.variables().merging(HomebrewCleanup.quietEnvironment)
        {
            $1
        }
        let unneeded = await CommandRunner.run(
            brew, ["autoremove", "--dry-run"], timeout: 60, environment: environment)
        let cleanup = await CommandRunner.run(
            brew, ["cleanup", "--prune=all", "--dry-run"], timeout: 60, environment: environment)
        brewUnneeded = HomebrewCleanup.unneededFormulae(fromDryRun: unneeded)
        brewCleanupBytes = HomebrewCleanup.freeableBytes(fromDryRun: cleanup)
    }

    /// What a Homebrew removal runs, which cannot be undone.
    enum BrewRemoval {
        case autoremove
        case cleanup

        var arguments: [String] {
            switch self {
            case .autoremove: ["autoremove"]
            case .cleanup: ["cleanup", "--prune=all"]
            }
        }
    }

    /// Runs the removal, then reads Homebrew and the disk again so the result is measured.
    func run(_ removal: BrewRemoval, subject: String) async {
        guard
            let brew = HomebrewCleanup.brewPaths.first(where: {
                FileManager.default.isExecutableFile(atPath: $0)
            })
        else {
            return
        }

        let wording = RemovalWording(.delete, subject: subject)
        let before = DiskStore.rawAvailableBytes()
        let environment = HomebrewEnvironment.variables().merging(HomebrewCleanup.quietEnvironment)
        {
            $1
        }
        let result = await CommandRunner.runChecked(
            brew, removal.arguments, timeout: 600, environment: environment)

        await readBrew()

        guard result.exitStatus == 0 else {
            toolsMessage = wording.failure(
                result.timedOut ? "It took too long." : "Homebrew refused.")

            return
        }

        let freed = max(0, DiskStore.rawAvailableBytes() - before)
        toolsMessage = "Deleted \(subject). Free space grew by \(formatBytes(freed))."
    }

    func readDocker() async {
        defer { loadingTools.remove(.docker) }

        dockerBuildCache = 0
        dockerDanglingImages = 0

        guard let docker = Self.dockerPath() else {
            dockerState = .missing

            return
        }

        guard await CommandRunner.runChecked(docker, ["info"], timeout: 5).exitStatus == 0 else {
            dockerState = .stopped

            return
        }

        dockerState = .running

        let usage = await CommandRunner.run(
            docker, ["system", "df", "--format", "{{json .}}"], timeout: 30)
        let images = await CommandRunner.run(
            docker, ["image", "ls", "-f", "dangling=true", "--format", "{{.Size}}"], timeout: 30)
        dockerBuildCache = DockerUsage.buildCacheBytes(fromSystemDF: usage)
        dockerDanglingImages = DockerUsage.totalBytes(fromSizes: images)
    }

    /// Prunes only what no container uses, then reads Docker again so the result is measured.
    func prune(_ kind: DockerPrune) async {
        guard let docker = Self.dockerPath() else {
            return
        }

        let before = dockerBuildCache + dockerDanglingImages
        let wording = RemovalWording(.delete, subject: kind.subject)
        let result = await CommandRunner.runChecked(docker, kind.arguments, timeout: 300)

        await readDocker()

        guard result.exitStatus == 0 else {
            toolsMessage = wording.failure(
                result.timedOut ? "It took too long." : "Docker refused.")

            return
        }

        let freed = max(0, before - dockerBuildCache - dockerDanglingImages)
        toolsMessage = "Deleted \(kind.subject). Docker now holds up to \(formatBytes(freed)) less."
    }

    nonisolated private static func gatherDeveloperData() -> DeveloperGather {
        let fileManager = FileManager.default
        let home = fileManager.homeDirectoryForCurrentUser
        var gathered = DeveloperGather()

        let xcodeRoot = home.appendingPathComponent("Library/Developer/Xcode")

        for (url, kind) in DeveloperData.xcodeItems(xcodeRoot: xcodeRoot) {
            let modified =
                (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?
                .contentModificationDate
            gathered.xcode.append((url, kind, modified))
        }

        for name in Self.projectFolders {
            gathered.builds += ProjectArtifacts.find(in: home.appendingPathComponent(name))
        }

        gathered.packageCaches = DeveloperData.packageCacheFolders(home: home)

        let backups = home.appendingPathComponent("Library/Application Support/MobileSync/Backup")
        let backupFolders =
            (try? fileManager.contentsOfDirectory(
                at: backups, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []

        for url in backupFolders {
            let plist =
                NSDictionary(contentsOf: url.appendingPathComponent("Info.plist"))
                as? [String: Any] ?? [:]
            let detail = DeveloperData.backupDetail(infoPlist: plist)
            gathered.backups.append((url, detail.name, detail.date))
        }

        return gathered
    }

    /// Moves folders to the Trash rather than deleting them so the user can undo it.
    func trash(_ ids: Set<DeveloperItem.ID>) async {
        let chosen = rows.filter { ids.contains($0.id) && $0.movesToTrash }
        guard !chosen.isEmpty else {
            return
        }

        let error = await Trash.recycle(chosen.map(\.path))
        let wording = RemovalWording(
            .trash,
            subject: RemovalWording.subject(
                count: chosen.count, size: formatBytes(chosen.reduce(0) { $0 + $1.bytes })))
        message = error.map(wording.failure) ?? wording.done
        await scan()
    }

    /// Deletes one runtime and reports the space that came back, measured afterwards.
    func delete(_ runtime: SimulatorRuntime) async {
        let wording = RemovalWording(.delete, subject: "the \(runtime.name) simulator")
        let before = DiskStore.rawAvailableBytes()
        let result = await CommandRunner.runChecked(
            "/usr/bin/xcrun", ["simctl", "runtime", "delete", runtime.id], timeout: 300)

        await scanTools()

        guard result.exitStatus == 0 else {
            toolsMessage = wording.failure(
                result.timedOut ? "It took too long." : "simctl refused.")

            return
        }

        let freed = max(0, DiskStore.rawAvailableBytes() - before)
        toolsMessage =
            "Deleted the \(runtime.name) simulator. Free space grew by \(formatBytes(freed))."
    }

    func deleteUnavailableSimulators() async {
        let count = unavailableSimulators
        guard count > 0 else {
            return
        }

        let wording = RemovalWording(
            .delete,
            subject: RemovalWording.subject(
                count: count, singular: "simulator", plural: "simulators"))
        _ = await CommandRunner.run(
            "/usr/bin/xcrun", ["simctl", "delete", "unavailable"], timeout: 120)
        await scanTools()
        toolsMessage =
            unavailableSimulators == 0
            ? wording.done : wording.failure("\(unavailableSimulators) are still listed.")
    }
}
