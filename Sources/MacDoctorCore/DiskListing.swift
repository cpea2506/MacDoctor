import Foundation

/// A folder's contents right now, without waiting for sizes, as Finder lists it. The caller
/// measures the folders afterwards.
public enum DiskListing {
    /// Marks folders as measuring instead of sizing them, so the listing returns at once.
    public static func entries(in folder: URL, fileManager: FileManager = .default) -> [DiskItem] {
        let keys: [URLResourceKey] = [
            .isDirectoryKey, .isSymbolicLinkKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey,
        ]
        // The URL variant reads attributes in bulk, which is much faster than the path variant.
        let urls =
            (try? fileManager.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: keys, options: [])) ?? []

        return urls.map { url in
            let values = try? url.resourceValues(forKeys: Set(keys))
            let isFolder = values?.isDirectory == true && values?.isSymbolicLink != true
            let bytes = Int64(values?.totalFileAllocatedSize ?? values?.fileAllocatedSize ?? 0)

            return DiskItem(
                bytes: isFolder ? 0 : bytes, path: url.path, isMeasuring: isFolder)
        }
    }
}
