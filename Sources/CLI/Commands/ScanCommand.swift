import ArgumentParser
import Foundation
import KatharsisCore

/// Command to scan for git repositories with AppleDouble corruption.
struct ScanCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "scan",
        abstract: "Scan for git repositories with AppleDouble corruption",
        discussion: """
        Scans a directory tree for git repositories that have corrupted pack
        index files caused by AppleDouble metadata.

        This is a read-only operation - no files are modified.
        """
    )

    @Argument(help: "Path to scan for git repositories")
    var path: String

    @Option(name: .long, help: "Maximum directory depth to search (default: 5)")
    var maxDepth: Int = 5

    @Flag(name: .shortAndLong, help: "Show verbose output including file paths")
    var verbose: Bool = false

    func run() throws {
        let expandedPath = (path as NSString).expandingTildeInPath
        let absolutePath = URL(fileURLWithPath: expandedPath).standardizedFileURL.path

        print("Scanning for corrupted git repositories: \(absolutePath)")
        print("")

        let results = GitRepoCleaner.scanWorkspace(at: absolutePath, maxDepth: maxDepth)

        if results.isEmpty {
            print("No corrupted git repositories found.")
            return
        }

        print("Found \(results.count) repository(ies) with AppleDouble corruption:\n")

        var totalFiles = 0
        for result in results {
            let repoName = URL(fileURLWithPath: result.repoPath).lastPathComponent
            print("  \(repoName)")

            if verbose {
                print("    Path: \(result.repoPath)")
                for file in result.filesFound {
                    let filename = URL(fileURLWithPath: file).lastPathComponent
                    print("    - \(filename)")
                }
            } else {
                print("    \(result.filesFound.count) corrupted file(s)")
            }

            totalFiles += result.filesFound.count
        }

        print("")
        print("Summary: \(results.count) repo(s), \(totalFiles) corrupted file(s)")
        print("")
        print("Run 'katharsis fix --all \(path)' to fix all repositories")
    }
}
