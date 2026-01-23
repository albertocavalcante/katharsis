import ArgumentParser
import Foundation
import KatharsisCore

/// Command to fix git repositories with corrupted pack indexes.
struct FixCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "fix",
        abstract: "Fix git repositories with corrupted pack indexes",
        discussion: """
        Removes AppleDouble files from .git/objects/pack/ that cause
        "non-monotonic index" errors during git operations.

        After cleaning, runs `git fsck` to verify the repository is healthy.
        """
    )

    @Argument(help: "Path to git repository or workspace")
    var path: String

    @Flag(name: .long, help: "Fix all git repos in the workspace recursively")
    var all: Bool = false

    @Flag(name: .long, help: "Show what would be cleaned without making changes")
    var dryRun: Bool = false

    @Flag(name: .long, help: "Permanently delete files instead of moving to Trash")
    var noTrash: Bool = false

    @Flag(name: .shortAndLong, help: "Show verbose output")
    var verbose: Bool = false

    func run() throws {
        let expandedPath = (path as NSString).expandingTildeInPath
        let absolutePath = URL(fileURLWithPath: expandedPath).standardizedFileURL.path

        if all {
            try fixWorkspace(at: absolutePath)
        } else {
            try fixSingleRepo(at: absolutePath)
        }
    }

    private func fixSingleRepo(at path: String) throws {
        guard GitVerifier.isGitRepository(at: path) else {
            print("Error: '\(path)' is not a git repository")
            throw ExitCode.failure
        }

        print("Fixing git repository: \(path)")

        if dryRun {
            print("(dry run - no changes will be made)")
        }

        let result = GitRepoCleaner.fix(
            repoPath: path,
            dryRun: dryRun,
            moveToTrash: !noTrash
        )

        printResult(result)

        if !result.success, !dryRun {
            throw ExitCode.failure
        }
    }

    private func fixWorkspace(at path: String) throws {
        print("Scanning workspace for git repositories: \(path)")

        if dryRun {
            print("(dry run - no changes will be made)")
        }

        let results = GitRepoCleaner.fixWorkspace(
            at: path,
            dryRun: dryRun,
            moveToTrash: !noTrash
        )

        if results.isEmpty {
            print("\nNo corrupted git repositories found.")
            return
        }

        print("\nFound \(results.count) repository(ies) with issues:\n")

        var hasFailures = false
        for result in results {
            printResult(result)
            print("")
            if !result.success, !dryRun {
                hasFailures = true
            }
        }

        if hasFailures {
            throw ExitCode.failure
        }
    }

    private func printResult(_ result: GitRepoCleanResult) {
        let repoName = URL(fileURLWithPath: result.repoPath).lastPathComponent
        print("Repository: \(repoName)")

        if verbose {
            print("  Path: \(result.repoPath)")
        }

        if let error = result.error {
            print("  Status: ERROR - \(error)")
            return
        }

        if result.filesFound.isEmpty {
            print("  Status: Clean (no AppleDouble files found)")
        } else {
            print("  Found: \(result.filesFound.count) corrupted file(s)")

            if verbose {
                for file in result.filesFound {
                    let filename = URL(fileURLWithPath: file).lastPathComponent
                    print("    - \(filename)")
                }
            }

            if !dryRun {
                print("  Cleaned: \(result.filesCleaned) file(s)")
            }
        }

        if let verification = result.verification {
            if verification.passed {
                print("  Verification: PASSED")
            } else {
                print("  Verification: FAILED")
                if verbose {
                    for error in verification.errors {
                        print("    - \(error)")
                    }
                }
            }
        }
    }
}
