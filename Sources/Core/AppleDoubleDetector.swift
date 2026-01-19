import Foundation

/// Detects AppleDouble files by validating the magic bytes.
///
/// AppleDouble format:
/// - Magic number: 0x00051607 (first 4 bytes)
/// - Version: 0x00020000 (AppleDouble v2)
///
/// This prevents false positives from files that happen to start with "._"
/// but aren't actually AppleDouble files.
enum AppleDoubleDetector {
    /// AppleDouble magic number (big-endian)
    static let magicNumber: UInt32 = 0x00051607

    /// Checks if a file at the given path is a valid AppleDouble file.
    /// - Parameter path: The file path to check
    /// - Returns: `true` if the file is an AppleDouble file
    static func isAppleDouble(at path: String) -> Bool {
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
              data.count == 4 else {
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
    static func findAppleDoubleFiles(in path: String) -> [String] {
        let fileManager = FileManager.default
        var results: [String] = []

        // Include hidden files since ._ files are "hidden"
        guard let enumerator = fileManager.enumerator(
            at: URL(fileURLWithPath: path),
            includingPropertiesForKeys: [.isRegularFileKey],
            options: []
        ) else {
            return results
        }

        while let url = enumerator.nextObject() as? URL {
            let filename = url.lastPathComponent

            // Quick filter: must start with "._"
            guard filename.hasPrefix("._") else { continue }

            // Validate it's actually an AppleDouble file
            if isAppleDouble(at: url.path) {
                results.append(url.path)
            }
        }

        return results
    }
}
