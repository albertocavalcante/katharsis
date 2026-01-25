import ArgumentParser
import Foundation
import KatharsisCore

/// Command to watch a directory and clean AppleDouble files in real-time.
struct WatchCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "watch",
        abstract: "Watch a directory and clean AppleDouble files in real-time",
        discussion: """
        Monitors a directory for new AppleDouble files and removes them immediately.
        This is useful for external drives or network shares where macOS continuously
        creates ._* files.

        The watcher runs until interrupted with Ctrl+C.

        For git repositories, use 'katharsis protect' instead to install hooks
        that clean after git operations.
        """
    )

    @Argument(help: "Path to watch")
    var path: String

    @Flag(name: .long, help: "Focus on .git directories with lower latency")
    var gitMode: Bool = false

    @Flag(name: .long, help: "Permanently delete files instead of moving to Trash")
    var noTrash: Bool = false

    @Flag(name: .shortAndLong, help: "Show verbose output")
    var verbose: Bool = false

    func run() throws {
        let expandedPath = (path as NSString).expandingTildeInPath
        let absolutePath = URL(fileURLWithPath: expandedPath).standardizedFileURL.path

        guard FileManager.default.fileExists(atPath: absolutePath) else {
            print("Error: Path does not exist: \(absolutePath)")
            throw ExitCode.failure
        }

        print("Watching for AppleDouble files: \(absolutePath)")
        if gitMode {
            print("Git mode: Using low-latency monitoring for .git directories")
        }
        print("Press Ctrl+C to stop")
        print("")

        // Initial clean
        let initialCount = Cleaner.cleanDirectory(at: absolutePath, moveToTrash: !noTrash)
        if initialCount > 0 {
            print("Initial clean: Removed \(initialCount) AppleDouble file(s)")
        }

        // Set up signal handler for graceful exit
        signal(SIGINT) { _ in
            print("\nStopping watcher...")
            Darwin.exit(0)
        }

        // Create monitor with appropriate configuration
        let config: FSEventsMonitorConfiguration = gitMode ? .gitPackDirectory : .default

        let monitor = FSEventsMonitor(
            path: absolutePath,
            configuration: config
        ) { [self] eventPaths in
            for eventPath in eventPaths {
                handleFileEvent(eventPath)
            }
        }

        monitor.start()

        // If git mode, also specifically watch .git/objects/pack directories
        var gitMonitors: [FSEventsMonitor] = []
        if gitMode {
            let gitDirs = findGitPackDirs(in: absolutePath)
            for gitDir in gitDirs {
                if verbose {
                    print("Watching git pack dir: \(gitDir)")
                }
                let gitMonitor = FSEventsMonitor(
                    path: gitDir,
                    configuration: .gitPackDirectory
                ) { [self] eventPaths in
                    for eventPath in eventPaths {
                        handleFileEvent(eventPath)
                    }
                }
                gitMonitor.start()
                gitMonitors.append(gitMonitor)
            }
        }

        // Keep running
        RunLoop.main.run()
    }

    private func handleFileEvent(_ path: String) {
        let url = URL(fileURLWithPath: path)
        let filename = url.lastPathComponent

        // Quick check for AppleDouble prefix
        guard filename.hasPrefix("._") else { return }

        // Validate it's actually an AppleDouble file
        guard AppleDoubleDetector.isAppleDouble(at: path) else { return }

        // Clean it
        if Cleaner.clean(path: path, moveToTrash: !noTrash) {
            if verbose {
                print("Cleaned: \(path)")
            } else {
                print("Cleaned: \(filename)")
            }
        }
    }

    private func findGitPackDirs(in path: String) -> [String] {
        var packDirs: [String] = []
        let fileManager = FileManager.default

        func search(in directory: String, depth: Int) {
            guard depth < 5 else { return }

            let gitPath = (directory as NSString).appendingPathComponent(".git")
            if fileManager.fileExists(atPath: gitPath) {
                if let gitDir = GitVerifier.findGitDir(at: directory) {
                    let packDir = (gitDir as NSString).appendingPathComponent("objects/pack")
                    if fileManager.fileExists(atPath: packDir) {
                        packDirs.append(packDir)
                    }
                }
                return // Don't recurse into git repos
            }

            guard let contents = try? fileManager.contentsOfDirectory(atPath: directory) else { return }

            for item in contents {
                guard !item.hasPrefix(".") else { continue }
                let itemPath = (directory as NSString).appendingPathComponent(item)
                var isDir: ObjCBool = false
                if fileManager.fileExists(atPath: itemPath, isDirectory: &isDir), isDir.boolValue {
                    search(in: itemPath, depth: depth + 1)
                }
            }
        }

        search(in: path, depth: 0)
        return packDirs
    }
}
