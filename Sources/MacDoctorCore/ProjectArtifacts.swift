import Foundation

/// A build or dependency folder of a project nobody has touched for a while. It can be rebuilt or
/// installed again, so it is only taking up space.
public struct BuildFolder: Sendable {
    public let url: URL
    public let project: URL
    public let label: String
    public let lastActivity: Date
}

public enum ProjectArtifacts {
    /// A folder name, the file beside it that proves it belongs to a project, and a label.
    private static let rules: [(folder: String, manifest: String, label: String)] = [
        ("node_modules", "package.json", "Node dependencies"),
        ("target", "Cargo.toml", "Rust build"),
        ("Pods", "Podfile", "CocoaPods"),
        (".build", "Package.swift", "SwiftPM build"),
    ]

    /// Python virtual environments are recognised by the file inside them, wherever they are named.
    private static let venvMarker = "pyvenv.cfg"

    /// Build folders under `root` whose project has had no activity for `days`. Activity is the newest
    /// of the project's manifest and its Git index and HEAD. The search is limited to `maxDepth`
    /// levels and never looks inside a folder it has already matched. The root is a parameter so
    /// tests can use a temporary folder.
    public static func find(
        in root: URL, maxDepth: Int = 4, now: Date = Date(), days: Int = 60,
        fileManager: FileManager = .default
    ) -> [BuildFolder] {
        var found: [BuildFolder] = []
        func modified(_ url: URL) -> Date? {
            (try? fileManager.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
        }
        func activity(of project: URL, manifest: String) -> Date? {
            [
                project.appendingPathComponent(manifest),
                project.appendingPathComponent(".git/index"),
                project.appendingPathComponent(".git/HEAD"),
            ].compactMap(modified).max()
        }
        func visit(_ folder: URL, depth: Int) {
            let children =
                (try? fileManager.contentsOfDirectory(
                    at: folder, includingPropertiesForKeys: nil, options: [])) ?? []
            let names = Set(children.map(\.lastPathComponent))
            var matched: Set<String> = []
            for rule in rules where names.contains(rule.folder) && names.contains(rule.manifest) {
                matched.insert(rule.folder)
                if let last = activity(of: folder, manifest: rule.manifest),
                    now.timeIntervalSince(last) > Double(days) * 86_400
                {
                    found.append(
                        BuildFolder(
                            url: folder.appendingPathComponent(rule.folder), project: folder,
                            label: rule.label, lastActivity: last))
                }
            }
            for child in children where !matched.contains(child.lastPathComponent) {
                var isDirectory: ObjCBool = false
                guard fileManager.fileExists(atPath: child.path, isDirectory: &isDirectory),
                    isDirectory.boolValue
                else {
                    continue
                }
                if fileManager.fileExists(atPath: child.appendingPathComponent(venvMarker).path) {
                    if let last = modified(child.appendingPathComponent(venvMarker)),
                        now.timeIntervalSince(last) > Double(days) * 86_400
                    {
                        found.append(
                            BuildFolder(
                                url: child, project: folder, label: "Python environment",
                                lastActivity: last))
                    }
                } else if depth < maxDepth, child.lastPathComponent != ".git" {
                    visit(child, depth: depth + 1)
                }
            }
        }
        visit(root, depth: 0)
        return found
    }
}
