import Foundation

/// A folder's contents as they are right now, without waiting for any sizes. Finder lists a folder
/// the same way: names first, folder sizes only when asked, because adding up a folder means
/// reading everything in it. The caller measures the folders afterwards and fills the sizes in.
public enum DiskListing {
    /// The entries directly inside `folder`, hidden ones included. A file carries its size on disk.
    /// A folder or package is marked as measuring with a size of zero. A symlink is listed as the
    /// small file it is and never followed.
    public static func entries(
        in folder: URL,
        fileManager: FileManager = .default
    ) -> [DiskItem] {
        let keys: [URLResourceKey] = [
            .isDirectoryKey, .isSymbolicLinkKey, .totalFileAllocatedSizeKey,
            .fileAllocatedSizeKey,
        ]
        // The URL variant reads attributes in bulk, which is much faster than the path variant.
        let urls =
            (try? fileManager.contentsOfDirectory(
                at: folder,
                includingPropertiesForKeys: keys,
                options: []
            )) ?? []
        return urls.map { url in
            let values = try? url.resourceValues(forKeys: Set(keys))
            let isFolder = values?.isDirectory == true && values?.isSymbolicLink != true
            let bytes = Int64(
                values?.totalFileAllocatedSize ?? values?.fileAllocatedSize ?? 0
            )
            return DiskItem(
                bytes: isFolder ? 0 : bytes,
                path: url.path,
                isMeasuring: isFolder
            )
        }
    }
}
