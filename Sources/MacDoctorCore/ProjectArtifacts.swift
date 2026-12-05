import Foundation

/// A build or dependency folder of a project nobody has touched for a while. It can be rebuilt or
/// installed again, so it is only taking up space.
public struct BuildFolder: Sendable {
    public let url: URL
    public let project: URL
    public let label: String
    public let lastActivity: Date

    public init(url: URL, project: URL, label: String, lastActivity: Date) {
        self.url = url
        self.project = project
        self.label = label
        self.lastActivity = lastActivity
    }
}

public enum ProjectArtifacts {
    /// A folder name, the files beside it of which one proves it belongs to a project, and a label.
    /// Only folders that tools rebuild or download again are listed. Names that are often source
    /// code too ("build", "dist", "vendor") are left out.
    fileprivate static let rules: [(folder: String, manifests: [String], label: String)] =
        [
            ("node_modules", ["package.json"], "Node dependencies"),
            ("target", ["Cargo.toml", "pom.xml"], "Rust or Maven build"),
            ("Pods", ["Podfile"], "CocoaPods"),
            (".build", ["Package.swift"], "SwiftPM build"),
            (".next", ["package.json"], "Next.js build"),
            (".nuxt", ["package.json"], "Nuxt build"),
            (".svelte-kit", ["package.json"], "SvelteKit build"),
            (".angular", ["package.json"], "Angular cache"),
            (".turbo", ["package.json"], "Turborepo cache"),
            (".parcel-cache", ["package.json"], "Parcel cache"),
            (
                ".gradle",
                [
                    "build.gradle", "build.gradle.kts", "settings.gradle",
                    "settings.gradle.kts",
                ],
                "Gradle cache"
            ),
            (".dart_tool", ["pubspec.yaml"], "Dart cache"),
        ]

    /// Python virtual environments are recognised by the file inside them, wherever they are named.
    fileprivate static let venvMarker = "pyvenv.cfg"

    /// Build folders under `root` whose project has had no activity for `days`. Activity is the newest
    /// of the project's manifest and its Git index and HEAD. The search is limited to `maxDepth`
    /// levels and never looks inside a folder it has already matched. The root is a parameter so
    /// tests can use a temporary folder.
    public static func find(
        in root: URL,
        maxDepth: Int = 4,
        now: Date = Date(),
        days: Int = 60,
        fileManager: FileManager = .default
    ) -> [BuildFolder] {
        let search = Search(
            maxDepth: maxDepth,
            now: now,
            staleAfter: Double(days) * 86_400,
            fileManager: fileManager
        )
        return search.visit(root, depth: 0)
    }

    /// The folders that running processes have as their working directory, from the output of
    /// `lsof -a -d cwd -Fn` (one `n<path>` line per process).
    public static func workingDirectories(fromLsof text: String) -> [String] {
        text.split(separator: "\n").filter { $0.hasPrefix("n/") }
            .map { String($0.dropFirst()) }
    }

    /// True when a running process works inside the project, such as a dev server, so its
    /// build folders are in use.
    public static func isInUse(
        _ folder: BuildFolder,
        workingDirectories: [String]
    ) -> Bool {
        let project = folder.project.standardizedFileURL.path
        return workingDirectories.contains {
            $0 == project || $0.hasPrefix(project + "/")
        }
    }

    /// One walk through a folder tree. Each step returns what it found, so nothing is shared.
    private struct Search {
        let maxDepth: Int
        let now: Date
        /// Seconds without activity before a project counts as untouched.
        let staleAfter: TimeInterval
        let fileManager: FileManager

        func visit(_ folder: URL, depth: Int) -> [BuildFolder] {
            let children =
                (try? fileManager.contentsOfDirectory(
                    at: folder,
                    includingPropertiesForKeys: nil,
                    options: []
                )) ?? []
            let names = Set(children.map(\.lastPathComponent))

            // A project's own build folders are reported and never searched inside.
            let projectRules = Self.rules.filter {
                names.contains($0.folder) && $0.manifests.contains(where: names.contains)
            }
            var found = projectRules.compactMap { staleBuildFolder(in: folder, rule: $0) }
            let reported = Set(projectRules.map(\.folder))

            for child in children
            where !reported.contains(child.lastPathComponent) && isDirectory(child) {
                if let venv = staleEnvironment(at: child, in: folder) {
                    found.append(venv)
                }
                else if !hasEnvironmentMarker(child), depth < maxDepth,
                    child.lastPathComponent != ".git"
                {
                    found += visit(child, depth: depth + 1)
                }
            }
            return found
        }

        private static var rules: [(folder: String, manifests: [String], label: String)] {
            ProjectArtifacts.rules
        }

        private func staleBuildFolder(
            in project: URL,
            rule: (folder: String, manifests: [String], label: String)
        ) -> BuildFolder? {
            // Activity is the newest of the manifests and the Git index and HEAD.
            let lastActivity = (rule.manifests + [".git/index", ".git/HEAD"])
                .map { project.appendingPathComponent($0) }
                .compactMap(modified).max()
            guard let lastActivity, isStale(lastActivity) else {
                return nil
            }
            return BuildFolder(
                url: project.appendingPathComponent(rule.folder),
                project: project,
                label: rule.label,
                lastActivity: lastActivity
            )
        }

        private func hasEnvironmentMarker(_ folder: URL) -> Bool {
            fileManager.fileExists(
                atPath: folder.appendingPathComponent(ProjectArtifacts.venvMarker).path
            )
        }

        private func staleEnvironment(at folder: URL, in parent: URL) -> BuildFolder? {
            guard hasEnvironmentMarker(folder),
                let last = modified(
                    folder.appendingPathComponent(ProjectArtifacts.venvMarker)
                ),
                isStale(last)
            else {
                return nil
            }
            return BuildFolder(
                url: folder,
                project: parent,
                label: "Python environment",
                lastActivity: last
            )
        }

        private func isStale(_ date: Date) -> Bool {
            now.timeIntervalSince(date) > staleAfter
        }

        private func isDirectory(_ url: URL) -> Bool {
            var isDirectory: ObjCBool = false
            return fileManager.fileExists(atPath: url.path, isDirectory: &isDirectory)
                && isDirectory.boolValue
        }

        private func modified(_ url: URL) -> Date? {
            (try? fileManager.attributesOfItem(atPath: url.path))?[.modificationDate]
                as? Date
        }
    }
}
