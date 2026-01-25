import Darwin
import Foundation

/// Detects AppleDouble files by validating the magic bytes.
///
/// AppleDouble format:
/// - Magic number: 0x00051607 (first 4 bytes)
/// - Version: 0x00020000 (AppleDouble v2)
///
/// This prevents false positives from files that happen to start with "._"
/// but aren't actually AppleDouble files.
public enum AppleDoubleDetector {
    /// AppleDouble magic number (big-endian)
    public static let magicNumber: UInt32 = 0x0005_1607

    /// Checks if a file at the given path is a valid AppleDouble file.
    /// - Parameter path: The file path to check
    /// - Returns: `true` if the file is an AppleDouble file
    public static func isAppleDouble(at path: String) -> Bool {
        let url = URL(fileURLWithPath: path)

        // Quick check: filename must start with "._"
        guard url.lastPathComponent.hasPrefix("._") else {
            return false
        }

        // Read the first 4 bytes and check magic number
        guard let handle = FileHandle(forReadingAtPath: path) else {
            return false
        }

        defer { try? handle.close() }

        guard let data = try? handle.read(upToCount: 4),
              data.count == 4
        else {
            return false
        }

        // Parse as big-endian UInt32
        let magic = data.withUnsafeBytes { bytes in
            bytes.load(as: UInt32.self).bigEndian
        }

        return magic == magicNumber
    }

    /// Scans a directory for AppleDouble files.
    /// - Parameter path: The directory path to scan
    /// - Returns: Array of paths to AppleDouble files
    public static func findAppleDoubleFiles(in path: String) -> [String] {
        var results: [String] = []

        func scanDirectory(_ dirPath: String) {
            // Use POSIX readdir to list directory contents including AppleDouble files.
            // FileManager.contentsOfDirectory filters out ._ files on macOS.
            guard let dir = opendir(dirPath) else {
                // Permission error or inaccessible directory - silently skip
                return
            }
            defer { closedir(dir) }

            while let entry = readdir(dir) {
                // Extract filename from dirent using withUnsafePointer to properly convert the tuple
                let filename = withUnsafePointer(to: entry.pointee.d_name) {
                    String(cString: UnsafeRawPointer($0).assumingMemoryBound(to: CChar.self))
                }

                // Skip . and ..
                if filename == "." || filename == ".." {
                    continue
                }

                let itemPath = (dirPath as NSString).appendingPathComponent(filename)
                let itemURL = URL(fileURLWithPath: itemPath)

                // Get resource values to check file type
                guard let resourceValues = try? itemURL.resourceValues(
                    forKeys: [.isDirectoryKey, .isSymbolicLinkKey]
                ) else {
                    continue
                }

                // Skip symlinks to prevent infinite loops
                if resourceValues.isSymbolicLink == true {
                    continue
                }

                if resourceValues.isDirectory == true {
                    // Recursively scan subdirectories (but not symlinked ones)
                    scanDirectory(itemPath)
                } else if filename.hasPrefix("._") {
                    // Potential AppleDouble file - validate magic bytes
                    if isAppleDouble(at: itemPath) {
                        results.append(itemPath)
                    }
                }
            }
        }

        scanDirectory(path)
        return results
    }
}
