import Foundation

/// Result of a single file cleaning operation.
public struct CleanResult {
    public let originalPath: String
    public let trashPath: String?
    public let success: Bool
    public let sizeBytes: Int64
}

/// Handles safe deletion of AppleDouble files.
public enum Cleaner {
    /// Cleans a single file.
    /// - Parameters:
    ///   - path: Path to the file to clean
    ///   - moveToTrash: If true, moves to Trash instead of permanent delete
    /// - Returns: `true` if the file was successfully cleaned
    @discardableResult
    public static func clean(path: String, moveToTrash: Bool = true) -> Bool {
        cleanWithResult(path: path, moveToTrash: moveToTrash).success
    }

    /// Cleans a single file and returns detailed result.
    /// - Parameters:
    ///   - path: Path to the file to clean
    ///   - moveToTrash: If true, moves to Trash instead of permanent delete
    /// - Returns: CleanResult with details about the operation
    public static func cleanWithResult(path: String, moveToTrash: Bool = true) -> CleanResult {
        let fileManager = FileManager.default
        let url = URL(fileURLWithPath: path)

        // Get file size before deletion
        let sizeBytes: Int64 = if let attrs = try? fileManager.attributesOfItem(atPath: path),
                                  let size = attrs[.size] as? Int64
        {
            size
        } else {
            0
        }

        do {
            var trashPath: String?
            if moveToTrash {
                var resultURL: NSURL?
                try fileManager.trashItem(at: url, resultingItemURL: &resultURL)
                trashPath = resultURL?.path
            } else {
                try fileManager.removeItem(at: url)
            }
            print("[Katharsis] Cleaned: \(url.lastPathComponent)")
            return CleanResult(originalPath: path, trashPath: trashPath, success: true, sizeBytes: sizeBytes)
        } catch {
            print("[Katharsis] Failed to clean \(path): \(error.localizedDescription)")
            return CleanResult(originalPath: path, trashPath: nil, success: false, sizeBytes: 0)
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

    /// Cleans all AppleDouble files in a directory and returns detailed results.
    /// - Parameters:
    ///   - path: Directory path to clean
    ///   - moveToTrash: If true, moves to Trash instead of permanent delete
    /// - Returns: Array of CleanResult for each file attempted
    public static func cleanDirectoryWithResults(at path: String, moveToTrash: Bool = true) -> [CleanResult] {
        let files = AppleDoubleDetector.findAppleDoubleFiles(in: path)
        return files.map { cleanWithResult(path: $0, moveToTrash: moveToTrash) }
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
