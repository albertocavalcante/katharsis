import Darwin
import Foundation

/// Result of cleaning a git repository.
public struct GitRepoCleanResult {
    public let repoPath: String
    public let filesFound: [String]
    public let filesCleaned: Int
    public let verification: GitVerifier.VerificationResult?
    public let error: String?

    public init(
        repoPath: String,
        filesFound: [String],
        filesCleaned: Int,
        verification: GitVerifier.VerificationResult?,
        error: String?
    ) {
        self.repoPath = repoPath
        self.filesFound = filesFound
        self.filesCleaned = filesCleaned
        self.verification = verification
        self.error = error
    }

    public var success: Bool {
        error == nil && (verification?.passed ?? true)
    }

    /// Human-readable summary.
    public var summary: String {
        if let error {
            return "Error: \(error)"
        }

        var parts: [String] = []
        parts.append("Found \(filesFound.count) corrupted file(s)")

        if filesCleaned > 0 {
            parts.append("cleaned \(filesCleaned)")
        }

        if let verification {
            parts.append(verification.passed ? "verified OK" : "verification failed")
        }

        return parts.joined(separator: ", ")
    }
}

/// Cleans git repositories of AppleDouble corruption.
public enum GitRepoCleaner {
    /// Finds AppleDouble files in .git/objects/pack/ that cause non-monotonic index errors.
    /// - Parameter repoPath: Path to the git repository
    /// - Returns: Array of paths to corrupted files
    public static func findCorruptedPackFiles(in repoPath: String) -> [String] {
        guard let gitDir = GitVerifier.findGitDir(at: repoPath) else {
            return []
        }

        // Build pack directory path
        let objectsDir = (gitDir as NSString).appendingPathComponent("objects")
        let packDir = (objectsDir as NSString).appendingPathComponent("pack")
        let fileManager = FileManager.default

        guard fileManager.fileExists(atPath: packDir) else {
            return []
        }

        var corrupted: [String] = []

        // Use POSIX readdir to list directory contents including AppleDouble files.
        // FileManager.contentsOfDirectory filters out ._ files on macOS.
        guard let dir = opendir(packDir) else {
            // Permission error - return empty
            return corrupted
        }
        defer { closedir(dir) }

        while let entry = readdir(dir) {
            // Extract filename from dirent using withUnsafePointer to properly convert the tuple
            let filename = withUnsafePointer(to: entry.pointee.d_name) {
                String(cString: UnsafeRawPointer($0).assumingMemoryBound(to: CChar.self))
            }

            // Skip . and ..
            if filename == "." || filename == ".." {
                continue
            }

            let itemPath = (packDir as NSString).appendingPathComponent(filename)

            // Skip symlinks
            let itemURL = URL(fileURLWithPath: itemPath)
            if let resourceValues = try? itemURL.resourceValues(forKeys: [.isSymbolicLinkKey]),
               resourceValues.isSymbolicLink == true
            {
                continue
            }

            if filename.hasPrefix("._") {
                if AppleDoubleDetector.isAppleDouble(at: itemPath) {
                    corrupted.append(itemPath)
                }
            }
        }

        return corrupted
    }

    /// Fixes a single git repository by removing AppleDouble corruption.
    /// - Parameters:
    ///   - repoPath: Path to the git repository
    ///   - dryRun: If true, only reports what would be cleaned
    ///   - moveToTrash: If true, moves files to Trash instead of deleting
    /// - Returns: Result of the cleaning operation
    public static func fix(repoPath: String, dryRun: Bool = false, moveToTrash: Bool = true) -> GitRepoCleanResult {
        // Verify it's a git repository
        guard GitVerifier.isGitRepository(at: repoPath) else {
            return GitRepoCleanResult(
                repoPath: repoPath,
                filesFound: [],
                filesCleaned: 0,
                verification: nil,
                error: "Not a git repository"
            )
        }

        // Find corrupted files
        let corrupted = findCorruptedPackFiles(in: repoPath)

        if corrupted.isEmpty {
            // No corruption found, still verify
            let verification = GitVerifier.verify(repoPath: repoPath)
            return GitRepoCleanResult(
                repoPath: repoPath,
                filesFound: [],
                filesCleaned: 0,
                verification: verification,
                error: nil
            )
        }

        // Dry run - just report
        if dryRun {
            return GitRepoCleanResult(
                repoPath: repoPath,
                filesFound: corrupted,
                filesCleaned: 0,
                verification: nil,
                error: nil
            )
        }

        // Clean the files
        var cleaned = 0
        for file in corrupted {
            if Cleaner.clean(path: file, moveToTrash: moveToTrash) {
                cleaned += 1
            }
        }

        // Verify after cleaning
        let verification = GitVerifier.verify(repoPath: repoPath)

        return GitRepoCleanResult(
            repoPath: repoPath,
            filesFound: corrupted,
            filesCleaned: cleaned,
            verification: verification,
            error: nil
        )
    }

    /// Scans a workspace for git repositories with AppleDouble corruption.
    /// - Parameters:
    ///   - path: Path to the workspace to scan
    ///   - maxDepth: Maximum directory depth to search (default: 5)
    /// - Returns: Array of results for repositories with issues
    public static func scanWorkspace(at path: String, maxDepth: Int = 5) -> [GitRepoCleanResult] {
        var results: [GitRepoCleanResult] = []
        let fileManager = FileManager.default

        func scan(directory: String, depth: Int) {
            guard depth <= maxDepth else { return }

            // Check if this is a git repo
            if GitVerifier.isGitRepository(at: directory) {
                let corrupted = findCorruptedPackFiles(in: directory)
                if !corrupted.isEmpty {
                    results.append(GitRepoCleanResult(
                        repoPath: directory,
                        filesFound: corrupted,
                        filesCleaned: 0,
                        verification: nil,
                        error: nil
                    ))
                }
                // Don't recurse into git repos
                return
            }

            // Scan subdirectories
            do {
                let contents = try fileManager.contentsOfDirectory(atPath: directory)
                for item in contents {
                    // Skip hidden directories (except we need .git detection above)
                    if item.hasPrefix(".") { continue }

                    let itemPath = (directory as NSString).appendingPathComponent(item)
                    var isDirectory: ObjCBool = false
                    if fileManager.fileExists(atPath: itemPath, isDirectory: &isDirectory),
                       isDirectory.boolValue
                    {
                        scan(directory: itemPath, depth: depth + 1)
                    }
                }
            } catch {
                // Ignore permission errors, etc.
            }
        }

        scan(directory: path, depth: 0)
        return results
    }

    /// Fixes all git repositories in a workspace.
    /// - Parameters:
    ///   - path: Path to the workspace
    ///   - dryRun: If true, only reports what would be cleaned
    ///   - moveToTrash: If true, moves files to Trash instead of deleting
    /// - Returns: Array of results for each repository processed
    public static func fixWorkspace(
        at path: String,
        dryRun: Bool = false,
        moveToTrash: Bool = true
    ) -> [GitRepoCleanResult] {
        let issues = scanWorkspace(at: path)

        if dryRun {
            return issues
        }

        return issues.map { issue in
            fix(repoPath: issue.repoPath, dryRun: false, moveToTrash: moveToTrash)
        }
    }
}
