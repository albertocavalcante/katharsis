import ArgumentParser
import Foundation
import KatharsisCore

/// Command to clean AppleDouble files from a directory.
struct CleanCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "clean",
        abstract: "Clean AppleDouble files from a directory",
        discussion: """
        Removes AppleDouble (._*) files from a directory and its subdirectories.
        Useful for cleaning external drives, USB sticks, or any filesystem
        that doesn't support extended attributes.

        Optionally cleans other macOS metadata like .DS_Store files.
        """
    )

    @Argument(help: "Path to clean")
    var path: String

    @Flag(name: .long, help: "Also clean .DS_Store and other macOS metadata")
    var metadata: Bool = false

    @Flag(name: .long, help: "Show what would be cleaned without making changes")
    var dryRun: Bool = false

    @Flag(name: .long, help: "Permanently delete files instead of moving to Trash")
    var noTrash: Bool = false

    @Flag(name: .shortAndLong, help: "Show verbose output")
    var verbose: Bool = false

    func run() throws {
        let expandedPath = (path as NSString).expandingTildeInPath
        let absolutePath = URL(fileURLWithPath: expandedPath).standardizedFileURL.path

        print("Cleaning AppleDouble files: \(absolutePath)")

        if dryRun {
            print("(dry run - no changes will be made)")
        }

        print("")

        // Clean AppleDouble files
        let appleDoubleCount = Cleaner.cleanDirectory(
            at: absolutePath,
            moveToTrash: !noTrash,
            dryRun: dryRun
        )

        if appleDoubleCount > 0 {
            let action = dryRun ? "Would clean" : "Cleaned"
            print("\(action) \(appleDoubleCount) AppleDouble file(s)")
        } else {
            print("No AppleDouble files found")
        }

        // Clean metadata if requested
        if metadata {
            print("")
            if dryRun {
                print("Would also clean macOS metadata files...")
            } else {
                let metadataCount = Cleaner.cleanMetadata(at: absolutePath, moveToTrash: !noTrash)
                if metadataCount > 0 {
                    print("Cleaned \(metadataCount) metadata item(s)")
                } else {
                    print("No macOS metadata found")
                }
            }
        }

        print("")
        print("Done.")
    }
}
