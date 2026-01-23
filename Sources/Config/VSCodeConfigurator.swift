import Foundation

/// Configures VS Code to hide AppleDouble and macOS metadata files.
enum VSCodeConfigurator {
    /// The patterns to add to files.exclude
    static let excludePatterns: [String: Bool] = [
        "**/._*": true,
        "**/.DS_Store": true,
        "**/.AppleDouble": true,
        "**/.Trashes": true,
        "**/.Spotlight-V100": true,
        "**/.fseventsd": true,
    ]

    /// Path to VS Code user settings
    static var settingsPath: URL {
        let homeDir = FileManager.default.homeDirectoryForCurrentUser
        return homeDir
            .appendingPathComponent("Library")
            .appendingPathComponent("Application Support")
            .appendingPathComponent("Code")
            .appendingPathComponent("User")
            .appendingPathComponent("settings.json")
    }

    /// Configures VS Code to exclude AppleDouble files.
    /// - Returns: `true` if configuration was successful
    @discardableResult
    static func configure() -> Bool {
        let fileManager = FileManager.default

        // Check if VS Code settings exist
        guard fileManager.fileExists(atPath: settingsPath.path) else {
            print("[Katharsis] VS Code settings not found at: \(settingsPath.path)")
            print("[Katharsis] Is VS Code installed?")
            return createNewSettings()
        }

        return updateExistingSettings()
    }

    private static func createNewSettings() -> Bool {
        let settings: [String: Any] = [
            "files.exclude": excludePatterns,
        ]

        do {
            let data = try JSONSerialization.data(withJSONObject: settings, options: [.prettyPrinted, .sortedKeys])

            // Create directory if needed
            let directory = settingsPath.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

            try data.write(to: settingsPath)
            print("[Katharsis] Created VS Code settings with file exclusions")
            return true
        } catch {
            print("[Katharsis] Failed to create VS Code settings: \(error.localizedDescription)")
            return false
        }
    }

    private static func updateExistingSettings() -> Bool {
        do {
            let data = try Data(contentsOf: settingsPath)

            // Parse existing settings
            guard var settings = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                print("[Katharsis] Failed to parse VS Code settings")
                return false
            }

            // Get or create files.exclude
            var filesExclude = settings["files.exclude"] as? [String: Bool] ?? [:]

            // Add our patterns
            var added = 0
            for (pattern, value) in excludePatterns {
                if filesExclude[pattern] == nil {
                    filesExclude[pattern] = value
                    added += 1
                }
            }

            if added == 0 {
                print("[Katharsis] VS Code already configured with all exclusion patterns")
                return true
            }

            settings["files.exclude"] = filesExclude

            // Write back
            let newData = try JSONSerialization.data(withJSONObject: settings, options: [.prettyPrinted, .sortedKeys])
            try newData.write(to: settingsPath)

            print("[Katharsis] Added \(added) exclusion patterns to VS Code settings")
            return true
        } catch {
            print("[Katharsis] Failed to update VS Code settings: \(error.localizedDescription)")
            return false
        }
    }

    /// Checks if VS Code is already configured.
    static func isConfigured() -> Bool {
        guard FileManager.default.fileExists(atPath: settingsPath.path) else {
            return false
        }

        do {
            let data = try Data(contentsOf: settingsPath)
            guard let settings = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let filesExclude = settings["files.exclude"] as? [String: Bool]
            else {
                return false
            }

            // Check if all our patterns are present
            for pattern in excludePatterns.keys {
                if filesExclude[pattern] == nil {
                    return false
                }
            }

            return true
        } catch {
            return false
        }
    }
}
