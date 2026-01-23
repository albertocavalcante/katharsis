import Foundation

/// Installs git hooks to automatically clean AppleDouble files after git operations.
public enum GitHookInstaller {
    /// Hook script content that runs katharsis fix
    private static let hookScript = """
    #!/bin/sh
    # Katharsis: Auto-clean AppleDouble files from git pack directory
    # This prevents "non-monotonic index" errors on exFAT/FAT32 volumes

    PACK_DIR="$(git rev-parse --git-dir)/objects/pack"

    if [ -d "$PACK_DIR" ]; then
        # Remove any AppleDouble files in pack directory
        find "$PACK_DIR" -name '._*' -type f -delete 2>/dev/null

        # Also clean the git directory root
        GIT_DIR="$(git rev-parse --git-dir)"
        find "$GIT_DIR" -maxdepth 1 -name '._*' -type f -delete 2>/dev/null
    fi
    """

    /// Hooks that should be installed for complete protection
    public static let protectedHooks = [
        "post-checkout",
        "post-merge",
        "post-rewrite",
        "post-receive",
        "post-commit",
    ]

    /// Result of hook installation
    public struct InstallResult {
        public let hook: String
        public let success: Bool
        public let message: String

        public init(hook: String, success: Bool, message: String) {
            self.hook = hook
            self.success = success
            self.message = message
        }
    }

    /// Installs a git hook in a repository.
    /// - Parameters:
    ///   - hookName: Name of the hook (e.g., "post-checkout")
    ///   - repoPath: Path to the git repository
    ///   - force: If true, overwrites existing hooks
    /// - Returns: Result of the installation
    public static func installHook(_ hookName: String, in repoPath: String, force: Bool = false) -> InstallResult {
        guard let gitDir = GitVerifier.findGitDir(at: repoPath) else {
            return InstallResult(hook: hookName, success: false, message: "Not a git repository")
        }

        let hooksDir = (gitDir as NSString).appendingPathComponent("hooks")
        let hookPath = (hooksDir as NSString).appendingPathComponent(hookName)
        let fileManager = FileManager.default

        // Create hooks directory if needed
        if !fileManager.fileExists(atPath: hooksDir) {
            do {
                try fileManager.createDirectory(atPath: hooksDir, withIntermediateDirectories: true)
            } catch {
                return InstallResult(
                    hook: hookName,
                    success: false,
                    message: "Failed to create hooks directory: \(error.localizedDescription)"
                )
            }
        }

        // Check for existing hook
        if fileManager.fileExists(atPath: hookPath) {
            // Check if it's already our hook
            if let content = try? String(contentsOfFile: hookPath, encoding: .utf8),
               content.contains("Katharsis")
            {
                return InstallResult(hook: hookName, success: true, message: "Already installed")
            }

            if !force {
                return InstallResult(
                    hook: hookName,
                    success: false,
                    message: "Hook already exists (use --force to overwrite)"
                )
            }

            // Backup existing hook
            let backupPath = hookPath + ".backup"
            do {
                if fileManager.fileExists(atPath: backupPath) {
                    try fileManager.removeItem(atPath: backupPath)
                }
                try fileManager.moveItem(atPath: hookPath, toPath: backupPath)
            } catch {
                return InstallResult(
                    hook: hookName,
                    success: false,
                    message: "Failed to backup existing hook: \(error.localizedDescription)"
                )
            }
        }

        // Write hook script
        do {
            try hookScript.write(toFile: hookPath, atomically: true, encoding: .utf8)

            // Make executable
            let attributes: [FileAttributeKey: Any] = [.posixPermissions: 0o755]
            try fileManager.setAttributes(attributes, ofItemAtPath: hookPath)

            return InstallResult(hook: hookName, success: true, message: "Installed successfully")
        } catch {
            return InstallResult(
                hook: hookName,
                success: false,
                message: "Failed to write hook: \(error.localizedDescription)"
            )
        }
    }

    /// Installs all recommended hooks in a repository.
    /// - Parameters:
    ///   - repoPath: Path to the git repository
    ///   - force: If true, overwrites existing hooks
    /// - Returns: Array of installation results
    public static func installAllHooks(in repoPath: String, force: Bool = false) -> [InstallResult] {
        protectedHooks.map { hookName in
            installHook(hookName, in: repoPath, force: force)
        }
    }

    /// Installs hooks globally using git config core.hooksPath.
    /// - Parameter force: If true, overwrites existing global hooks
    /// - Returns: Success status and message
    public static func installGlobalHooks(force: Bool = false) -> (success: Bool, message: String) {
        let homeDir = FileManager.default.homeDirectoryForCurrentUser
        let globalHooksDir = homeDir.appendingPathComponent(".config/katharsis/hooks")
        let fileManager = FileManager.default

        // Create global hooks directory
        do {
            try fileManager.createDirectory(at: globalHooksDir, withIntermediateDirectories: true)
        } catch {
            return (false, "Failed to create hooks directory: \(error.localizedDescription)")
        }

        // Install each hook
        var allSuccess = true
        for hookName in protectedHooks {
            let hookPath = globalHooksDir.appendingPathComponent(hookName)

            // Check existing
            if fileManager.fileExists(atPath: hookPath.path) {
                if let content = try? String(contentsOf: hookPath, encoding: .utf8),
                   content.contains("Katharsis")
                {
                    continue // Already installed
                }
                if !force {
                    allSuccess = false
                    continue
                }
            }

            do {
                try hookScript.write(to: hookPath, atomically: true, encoding: .utf8)
                try fileManager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: hookPath.path)
            } catch {
                allSuccess = false
            }
        }

        if !allSuccess, !force {
            return (false, "Some hooks already exist. Use --force to overwrite, or configure manually.")
        }

        // Set git config
        let result = ProcessRunner.run("git", args: ["config", "--global", "core.hooksPath", globalHooksDir.path])
        if !result.success {
            return (false, "Hooks installed but failed to set git config: \(result.stderr)")
        }

        return (true, "Global hooks installed at \(globalHooksDir.path)")
    }

    /// Removes katharsis hooks from a repository.
    /// - Parameter repoPath: Path to the git repository
    /// - Returns: Number of hooks removed
    public static func removeHooks(from repoPath: String) -> Int {
        guard let gitDir = GitVerifier.findGitDir(at: repoPath) else {
            return 0
        }

        let hooksDir = (gitDir as NSString).appendingPathComponent("hooks")
        let fileManager = FileManager.default
        var removed = 0

        for hookName in protectedHooks {
            let hookPath = (hooksDir as NSString).appendingPathComponent(hookName)

            guard fileManager.fileExists(atPath: hookPath),
                  let content = try? String(contentsOfFile: hookPath, encoding: .utf8),
                  content.contains("Katharsis")
            else {
                continue
            }

            // Restore backup if exists
            let backupPath = hookPath + ".backup"
            do {
                try fileManager.removeItem(atPath: hookPath)
                if fileManager.fileExists(atPath: backupPath) {
                    try fileManager.moveItem(atPath: backupPath, toPath: hookPath)
                }
                removed += 1
            } catch {
                // Ignore errors
            }
        }

        return removed
    }

    /// Checks if hooks are installed in a repository.
    /// - Parameter repoPath: Path to the git repository
    /// - Returns: Array of hook names that are installed
    public static func installedHooks(in repoPath: String) -> [String] {
        guard let gitDir = GitVerifier.findGitDir(at: repoPath) else {
            return []
        }

        let hooksDir = (gitDir as NSString).appendingPathComponent("hooks")
        var installed: [String] = []

        for hookName in protectedHooks {
            let hookPath = (hooksDir as NSString).appendingPathComponent(hookName)
            if let content = try? String(contentsOfFile: hookPath, encoding: .utf8),
               content.contains("Katharsis")
            {
                installed.append(hookName)
            }
        }

        return installed
    }
}
