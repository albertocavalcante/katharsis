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
        let fileManager = FileManager.default
        var results: [String] = []

        // Use shell ls to reliably list all files including hidden AppleDouble files
        // (FileManager.contentsOfDirectory doesn't return ._ files on macOS)
        func scanDirectory(_ dirPath: String) {
            let lsResult = ProcessRunner.run("ls", args: ["-la", dirPath])
            guard lsResult.success else { return }

            let lines = lsResult.stdout.components(separatedBy: "\n")
            for line in lines {
                let components = line.components(separatedBy: " ").filter { !$0.isEmpty }
                guard components.count >= 9 else { continue }
                let filename = components[8...].joined(separator: " ")

                // Skip . and ..
                if filename == "." || filename == ".." { continue }

                let itemPath = (dirPath as NSString).appendingPathComponent(filename)
                var isDirectory: ObjCBool = false

                guard fileManager.fileExists(atPath: itemPath, isDirectory: &isDirectory) else {
                    continue
                }

                if isDirectory.boolValue {
                    // Recursively scan subdirectories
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
