import AppKit
import SwiftUI

/// A file's real icon, with a generic document fallback.
struct FileIconView: View {
    let path: String
    var size: CGFloat = 16

    var body: some View {
        Image(nsImage: IconCache.shared.icon(for: path))
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
            // The name beside it says what the item is. The icon is decoration.
            .accessibilityHidden(true)
    }
}

/// The cache that avoids a LaunchServices icon lookup for every row on every refresh.
@MainActor
private final class IconCache {
    static let shared = IconCache()

    private var images: [String: NSImage] = [:]

    func icon(for path: String) -> NSImage {
        if let image = images[path] {
            return image
        }

        if images.count > 400 {
            images.removeAll()
        }

        let image = NSWorkspace.shared.icon(forFile: path)
        images[path] = image

        return image
    }
}
