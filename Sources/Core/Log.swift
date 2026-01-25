import Foundation
import os

/// Unified logging infrastructure for Katharsis using Apple's os.Logger.
///
/// Usage:
/// ```swift
/// Log.core.info("Started monitoring: \(path)")
/// Log.core.error("Failed to create stream: \(error)")
/// Log.app.debug("Volume mounted: \(volume.name)")
/// ```
///
/// View logs in Console.app by filtering for subsystem "com.katharsis"
public enum Log {
    /// Bundle identifier used as the logging subsystem
    private static let subsystem = "com.katharsis"

    // MARK: - Loggers by Component

    /// Logger for Core operations (file detection, cleaning, git operations)
    public static let core = Logger(subsystem: subsystem, category: "core")

    /// Logger for App/UI operations (status bar, notifications, settings)
    public static let app = Logger(subsystem: subsystem, category: "app")

    /// Logger for CLI commands
    public static let cli = Logger(subsystem: subsystem, category: "cli")

    /// Logger for file system monitoring
    public static let monitor = Logger(subsystem: subsystem, category: "monitor")

    /// Logger for configuration operations
    public static let config = Logger(subsystem: subsystem, category: "config")

    /// Logger for permission-related operations
    public static let permissions = Logger(subsystem: subsystem, category: "permissions")
}

// MARK: - Convenience Extensions

public extension Logger {
    /// Logs a success message at info level with a checkmark prefix.
    /// - Parameter message: The message to log
    func success(_ message: String) {
        info("✓ \(message)")
    }

    /// Logs a failure message at error level with an X prefix.
    /// - Parameter message: The message to log
    func failure(_ message: String) {
        error("✗ \(message)")
    }
}
