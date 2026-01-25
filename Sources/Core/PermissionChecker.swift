#if os(macOS)
    import AppKit
#endif
import Foundation

/// Checks and manages macOS permissions for file access operations.
public enum PermissionChecker {
    /// Permission status for Full Disk Access.
    public enum Status: Equatable, CustomStringConvertible {
        /// Full Disk Access is granted
        case granted
        /// Full Disk Access is denied or not yet granted
        case denied
        /// Unable to determine status (e.g., no TCC paths exist to probe)
        case unknown

        public var description: String {
            switch self {
            case .granted:
                "Full Disk Access is granted"
            case .denied:
                "Full Disk Access is not granted"
            case .unknown:
                "Unable to determine Full Disk Access status"
            }
        }

        /// Whether this status indicates the app can access protected files.
        public var canAccessProtectedFiles: Bool {
            self == .granted
        }
    }

    // MARK: - Caching

    // Thread-safe cache for the most recent Full Disk Access status.
    // Access is synchronized with a lock to avoid data races from
    // concurrent calls on background queues.
    private static let cacheLock = NSLock()
    // These backing vars are protected by cacheLock - nonisolated(unsafe) silences Swift 6 warnings
    private nonisolated(unsafe) static var _cachedStatus: Status?
    private nonisolated(unsafe) static var _cacheTimestamp: Date?
    private static let cacheDuration: TimeInterval = 30 // seconds

    private static var cachedStatus: Status? {
        get {
            cacheLock.lock()
            defer { cacheLock.unlock() }
            return _cachedStatus
        }
        set {
            cacheLock.lock()
            defer { cacheLock.unlock() }
            _cachedStatus = newValue
        }
    }

    private static var cacheTimestamp: Date? {
        get {
            cacheLock.lock()
            defer { cacheLock.unlock() }
            return _cacheTimestamp
        }
        set {
            cacheLock.lock()
            defer { cacheLock.unlock() }
            _cacheTimestamp = newValue
        }
    }

    /// Clears the cached FDA status, forcing a fresh check on next query.
    public static func clearCache() {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        _cachedStatus = nil
        _cacheTimestamp = nil
    }

    // MARK: - TCC Protected Paths

    /// Well-known paths protected by TCC (Transparency, Consent, and Control).
    /// Access to these paths requires Full Disk Access permission.
    public static var tccProtectedPaths: [String] {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return [
            "\(home)/Library/Safari",
            "\(home)/Library/Mail",
            "\(home)/Library/Messages",
            "\(home)/Library/Cookies",
            "/Library/Application Support/com.apple.TCC",
        ]
    }

    // MARK: - Full Disk Access Status

    /// Checks the current Full Disk Access status.
    ///
    /// Results are cached for 30 seconds to avoid repeated filesystem probes.
    /// Use `clearCache()` to force a fresh check.
    ///
    /// This works by attempting to access a TCC-protected path. If access succeeds,
    /// FDA is granted. If it fails with a permission error, FDA is denied.
    ///
    /// - Returns: The current FDA status.
    public static func fullDiskAccessStatus() -> Status {
        // Return cached value if still valid
        if let cached = cachedStatus,
           let timestamp = cacheTimestamp,
           Date().timeIntervalSince(timestamp) < cacheDuration
        {
            return cached
        }

        let status = checkFullDiskAccessStatus()
        cachedStatus = status
        cacheTimestamp = Date()
        return status
    }

    /// Performs the actual FDA check without caching.
    private static func checkFullDiskAccessStatus() -> Status {
        let fileManager = FileManager.default

        for path in tccProtectedPaths {
            let url = URL(fileURLWithPath: path)

            // First check if path exists
            var isDirectory: ObjCBool = false
            guard fileManager.fileExists(atPath: path, isDirectory: &isDirectory) else {
                continue
            }

            // Try to list contents (this requires FDA for TCC-protected directories)
            do {
                _ = try fileManager.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)
                return .granted
            } catch let error as NSError {
                // NSFileReadNoPermissionError (257) or related permission errors indicate FDA is not granted
                // Error domain: NSCocoaErrorDomain, code: 257 = "The file couldn't be opened because you don't have
                // permission"
                let permissionDeniedCodes = [
                    NSFileReadNoPermissionError, // 257
                    NSFileReadUnknownError, // 256
                ]
                if error.domain == NSCocoaErrorDomain, permissionDeniedCodes.contains(error.code) {
                    return .denied
                }
                // Other errors - try next path
                continue
            }
        }

        // If we couldn't determine status from any path
        return .unknown
    }

    // MARK: - Path Accessibility

    /// Checks if a specific path is accessible for reading.
    ///
    /// - Parameter path: The path to check.
    /// - Returns: `true` if the path exists and is readable.
    public static func canAccess(path: String) -> Bool {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: path) else {
            return false
        }
        return fileManager.isReadableFile(atPath: path)
    }

    /// Checks if a volume is accessible.
    ///
    /// - Parameter path: The volume mount path (e.g., "/Volumes/MyDrive").
    /// - Returns: `true` if the volume exists and is accessible.
    public static func canAccessVolume(at path: String) -> Bool {
        let fileManager = FileManager.default

        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: path, isDirectory: &isDirectory),
              isDirectory.boolValue
        else {
            return false
        }

        do {
            _ = try fileManager.contentsOfDirectory(atPath: path)
            return true
        } catch {
            return false
        }
    }

    /// Checks if we can write to a specific path.
    ///
    /// - Parameter path: The path to check.
    /// - Returns: `true` if the path is writable.
    public static func canWrite(to path: String) -> Bool {
        FileManager.default.isWritableFile(atPath: path)
    }

    // MARK: - System Settings

    /// URL to open the Full Disk Access settings in System Preferences/Settings.
    public static var fullDiskAccessSettingsURL: URL? {
        // Works for both System Preferences (macOS 12-) and System Settings (macOS 13+)
        URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")
    }

    /// Opens the Full Disk Access settings panel.
    ///
    /// - Returns: `true` if the settings were opened successfully.
    @discardableResult
    public static func openFullDiskAccessSettings() -> Bool {
        guard let url = fullDiskAccessSettingsURL else {
            return false
        }

        #if os(macOS)
            return NSWorkspace.shared.open(url)
        #else
            return false
        #endif
    }

    // MARK: - Permission Request Helpers

    /// Checks if the app needs to request Full Disk Access.
    ///
    /// - Returns: `true` if FDA is not granted.
    public static var needsFullDiskAccess: Bool {
        fullDiskAccessStatus() != .granted
    }

    /// Checks if we have sufficient permissions to clean a path.
    ///
    /// - Parameter path: The path to check.
    /// - Returns: A tuple with (canRead, canWrite) permissions.
    public static func permissionsFor(path: String) -> (canRead: Bool, canWrite: Bool) {
        let fileManager = FileManager.default
        return (
            canRead: fileManager.isReadableFile(atPath: path),
            canWrite: fileManager.isWritableFile(atPath: path)
        )
    }

    /// Determines why a path might be inaccessible.
    ///
    /// - Parameter path: The path to analyze.
    /// - Returns: A human-readable explanation of the access issue, or nil if accessible.
    public static func accessIssueDescription(for path: String) -> String? {
        let fileManager = FileManager.default

        guard fileManager.fileExists(atPath: path) else {
            return "Path does not exist"
        }

        guard fileManager.isReadableFile(atPath: path) else {
            // Check if it's a TCC-protected path
            if tccProtectedPaths.contains(where: { path.hasPrefix($0) }) {
                return "This path requires Full Disk Access permission"
            }
            return "Read permission denied"
        }

        guard fileManager.isWritableFile(atPath: path) else {
            return "Write permission denied"
        }

        return nil
    }
}
