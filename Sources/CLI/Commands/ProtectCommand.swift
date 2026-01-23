import ArgumentParser
import Foundation
import KatharsisCore

/// Command to install git hooks for automatic protection.
struct ProtectCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "protect",
        abstract: "Install git hooks to automatically prevent AppleDouble corruption",
        discussion: """
        Installs git hooks that automatically clean AppleDouble files after
        git operations (checkout, merge, pull, etc.).

        This prevents "non-monotonic index" errors when working with git
        repositories on exFAT/FAT32 volumes.

        You can protect individual repositories or install global hooks
        that apply to all repositories.
        """,
        subcommands: [
            ProtectRepo.self,
            ProtectGlobal.self,
            ProtectStatus.self,
            ProtectRemove.self,
        ],
        defaultSubcommand: ProtectRepo.self
    )
}

/// Protect a single repository.
struct ProtectRepo: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "repo",
        abstract: "Install hooks in a specific git repository"
    )

    @Argument(help: "Path to git repository (defaults to current directory)")
    var path: String = "."

    @Flag(name: .long, help: "Overwrite existing hooks")
    var force: Bool = false

    func run() throws {
        let expandedPath = (path as NSString).expandingTildeInPath
        let absolutePath = URL(fileURLWithPath: expandedPath).standardizedFileURL.path

        guard GitVerifier.isGitRepository(at: absolutePath) else {
            print("Error: '\(absolutePath)' is not a git repository")
            throw ExitCode.failure
        }

        print("Installing git hooks in: \(absolutePath)")
        print("")

        let results = GitHookInstaller.installAllHooks(in: absolutePath, force: force)

        var hasFailure = false
        for result in results {
            let status = result.success ? "✓" : "✗"
            print("  \(status) \(result.hook): \(result.message)")
            if !result.success, !result.message.contains("Already installed") {
                hasFailure = true
            }
        }

        print("")
        if hasFailure {
            print("Some hooks failed to install. Use --force to overwrite existing hooks.")
            throw ExitCode.failure
        } else {
            print("Repository is now protected from AppleDouble corruption.")
        }
    }
}

/// Install global hooks for all repositories.
struct ProtectGlobal: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "global",
        abstract: "Install global hooks that apply to all git repositories"
    )

    @Flag(name: .long, help: "Overwrite existing hooks")
    var force: Bool = false

    func run() throws {
        print("Installing global git hooks...")
        print("")

        let (success, message) = GitHookInstaller.installGlobalHooks(force: force)

        if success {
            print("✓ \(message)")
            print("")
            print("All git repositories will now be protected from AppleDouble corruption.")
            print("")
            print("Note: This sets git's core.hooksPath globally. If you have existing")
            print("repository-specific hooks, they will be bypassed. You can remove")
            print("global protection with: katharsis protect remove --global")
        } else {
            print("✗ \(message)")
            throw ExitCode.failure
        }
    }
}

/// Check protection status.
struct ProtectStatus: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "status",
        abstract: "Check if a repository is protected"
    )

    @Argument(help: "Path to git repository (defaults to current directory)")
    var path: String = "."

    func run() throws {
        let expandedPath = (path as NSString).expandingTildeInPath
        let absolutePath = URL(fileURLWithPath: expandedPath).standardizedFileURL.path

        guard GitVerifier.isGitRepository(at: absolutePath) else {
            print("Error: '\(absolutePath)' is not a git repository")
            throw ExitCode.failure
        }

        let repoName = URL(fileURLWithPath: absolutePath).lastPathComponent
        print("Protection status for: \(repoName)")
        print("")

        // Check local hooks
        let localHooks = GitHookInstaller.installedHooks(in: absolutePath)
        if !localHooks.isEmpty {
            print("Local hooks installed:")
            for hook in localHooks {
                print("  ✓ \(hook)")
            }
        } else {
            print("No local katharsis hooks installed.")
        }

        // Check global hooks
        let globalResult = ProcessRunner.run("git", args: ["config", "--global", "core.hooksPath"])
        if globalResult.success, !globalResult.stdout.isEmpty {
            let globalPath = globalResult.stdout
            if globalPath.contains("katharsis") {
                print("")
                print("Global hooks active: \(globalPath)")
            }
        }

        // Check for corruption
        print("")
        let corrupted = GitRepoCleaner.findCorruptedPackFiles(in: absolutePath)
        if corrupted.isEmpty {
            print("Repository status: Clean ✓")
        } else {
            print("Repository status: \(corrupted.count) corrupted file(s) found!")
            print("Run 'katharsis fix \(path)' to repair.")
        }
    }
}

/// Remove protection hooks.
struct ProtectRemove: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "remove",
        abstract: "Remove katharsis hooks from a repository"
    )

    @Argument(help: "Path to git repository (defaults to current directory)")
    var path: String = "."

    @Flag(name: .long, help: "Remove global hooks instead of local")
    var global: Bool = false

    func run() throws {
        if global {
            print("Removing global hooks...")

            // Unset core.hooksPath
            let result = ProcessRunner.run("git", args: ["config", "--global", "--unset", "core.hooksPath"])
            if result.success || result.stderr.contains("unset") {
                print("✓ Global hooks disabled")
            } else {
                print("Note: No global hooks were configured")
            }
            return
        }

        let expandedPath = (path as NSString).expandingTildeInPath
        let absolutePath = URL(fileURLWithPath: expandedPath).standardizedFileURL.path

        guard GitVerifier.isGitRepository(at: absolutePath) else {
            print("Error: '\(absolutePath)' is not a git repository")
            throw ExitCode.failure
        }

        let removed = GitHookInstaller.removeHooks(from: absolutePath)
        if removed > 0 {
            print("Removed \(removed) katharsis hook(s)")
        } else {
            print("No katharsis hooks found to remove")
        }
    }
}
