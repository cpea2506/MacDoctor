import AppKit
import SwiftUI

/// Real Finder icon for a path, with a generic document fallback.
struct FileIconView: View {
    let path: String
    var size: CGFloat = 16

    var body: some View {
        Image(nsImage: IconCache.shared.icon(for: path))
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
    }
}

/// Avoids a LaunchServices icon lookup for every row on every refresh.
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
        let image = Self.rasterized(NSWorkspace.shared.icon(forFile: path))
        images[path] = image
        return image
    }

    /// NSWorkspace icons draw lazily and can blink when the app is re-activated. A fixed bitmap never does.
    private static func rasterized(_ icon: NSImage, points: CGFloat = 32) -> NSImage {
        let pixels = Int(points * 2)
        guard
            let rep = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                samplesPerPixel: 4,
                hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0,
                bitsPerPixel: 0),
            let context = NSGraphicsContext(bitmapImageRep: rep)
        else {
            return icon
        }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        icon.draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels))
        NSGraphicsContext.restoreGraphicsState()
        let result = NSImage(size: NSSize(width: points, height: points))
        result.addRepresentation(rep)
        return result
    }
}
