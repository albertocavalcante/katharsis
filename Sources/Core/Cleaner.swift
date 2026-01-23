import Foundation

/// Handles safe deletion of AppleDouble files.
public enum Cleaner {
    /// Cleans a single file.
    /// - Parameters:
    ///   - path: Path to the file to clean
    ///   - moveToTrash: If true, moves to Trash instead of permanent delete
    /// - Returns: `true` if the file was successfully cleaned
    @discardableResult
    public static func clean(path: String, moveToTrash: Bool = true) -> Bool {
        let fileManager = FileManager.default
        let url = URL(fileURLWithPath: path)

        do {
            if moveToTrash {
                try fileManager.trashItem(at: url, resultingItemURL: nil)
            } else {
                try fileManager.removeItem(at: url)
            }
            print("[Katharsis] Cleaned: \(url.lastPathComponent)")
            return true
        } catch {
            print("[Katharsis] Failed to clean \(path): \(error.localizedDescription)")
            return false
        }
    }

    /// Cleans all AppleDouble files in a directory.
    /// - Parameters:
    ///   - path: Directory path to clean
    ///   - moveToTrash: If true, moves to Trash instead of permanent delete
    ///   - dryRun: If true, only reports what would be cleaned
    /// - Returns: Number of files cleaned (or would be cleaned in dry run)
    public static func cleanDirectory(at path: String, moveToTrash: Bool = true, dryRun: Bool = false) -> Int {
        let files = AppleDoubleDetector.findAppleDoubleFiles(in: path)

        if dryRun {
            for file in files {
                print("[Katharsis] Would clean: \(file)")
            }
            return files.count
        }

        var cleaned = 0
        for file in files {
            if clean(path: file, moveToTrash: moveToTrash) {
                cleaned += 1
            }
        }

        return cleaned
    }

    /// Cleans common macOS metadata files from a directory.
    /// This includes .DS_Store, .Spotlight-V100, .Trashes, .fseventsd
    /// - Parameters:
    ///   - path: Directory path to clean
    ///   - moveToTrash: If true, moves to Trash instead of permanent delete
    /// - Returns: Number of items cleaned
    public static func cleanMetadata(at path: String, moveToTrash: Bool = true) -> Int {
        let metadataPatterns = [
            ".DS_Store",
            ".Spotlight-V100",
            ".Trashes",
            ".fseventsd",
            ".TemporaryItems",
        ]

        let fileManager = FileManager.default
        var cleaned = 0

        // Clean root level metadata
        for pattern in metadataPatterns {
            let itemPath = (path as NSString).appendingPathComponent(pattern)
            if fileManager.fileExists(atPath: itemPath) {
                let url = URL(fileURLWithPath: itemPath)
                do {
                    if moveToTrash {
                        try fileManager.trashItem(at: url, resultingItemURL: nil)
                    } else {
                        try fileManager.removeItem(at: url)
                    }
                    print("[Katharsis] Cleaned metadata: \(pattern)")
                    cleaned += 1
                } catch {
                    print("[Katharsis] Failed to clean \(pattern): \(error.localizedDescription)")
                }
            }
        }

        // Recursively find and clean .DS_Store files
        if let enumerator = fileManager.enumerator(
            at: URL(fileURLWithPath: path),
            includingPropertiesForKeys: nil,
            options: []
        ) {
            while let url = enumerator.nextObject() as? URL {
                if url.lastPathComponent == ".DS_Store" {
                    do {
                        if moveToTrash {
                            try fileManager.trashItem(at: url, resultingItemURL: nil)
                        } else {
                            try fileManager.removeItem(at: url)
                        }
                        cleaned += 1
                    } catch {
                        // Ignore errors for individual files
                    }
                }
            }
        }

        return cleaned
    }
}
