import Foundation

/// Verifies git repository integrity using `git fsck`.
public enum GitVerifier {
    /// Result of a git fsck verification.
    public struct VerificationResult {
        public let passed: Bool
        public let errors: [String]
        public let warnings: [String]
        public let rawOutput: String

        public init(passed: Bool, errors: [String], warnings: [String], rawOutput: String) {
            self.passed = passed
            self.errors = errors
            self.warnings = warnings
            self.rawOutput = rawOutput
        }

        /// Human-readable summary.
        public var summary: String {
            if passed {
                return "Repository verification passed"
            } else {
                let errorCount = errors.count
                let warningCount = warnings.count
                return "Verification found \(errorCount) error(s), \(warningCount) warning(s)"
            }
        }
    }

    /// Checks if a path is a git repository.
    /// - Parameter path: The path to check
    /// - Returns: `true` if the path contains a `.git` directory or is a bare repo
    public static func isGitRepository(at path: String) -> Bool {
        let fileManager = FileManager.default
        let gitPath = (path as NSString).appendingPathComponent(".git")

        // Check for .git directory (normal repo)
        var isDirectory: ObjCBool = false
        if fileManager.fileExists(atPath: gitPath, isDirectory: &isDirectory) {
            return isDirectory.boolValue || !isDirectory.boolValue // .git can be file (worktree)
        }

        // Check for bare repo (has HEAD file directly)
        let headPath = (path as NSString).appendingPathComponent("HEAD")
        let objectsPath = (path as NSString).appendingPathComponent("objects")
        return fileManager.fileExists(atPath: headPath) && fileManager.fileExists(atPath: objectsPath)
    }

    /// Finds the .git directory for a repository.
    /// - Parameter repoPath: Path to the repository
    /// - Returns: Path to the .git directory, or nil if not found
    public static func findGitDir(at repoPath: String) -> String? {
        let fileManager = FileManager.default
        let gitPath = (repoPath as NSString).appendingPathComponent(".git")

        var isDirectory: ObjCBool = false
        if fileManager.fileExists(atPath: gitPath, isDirectory: &isDirectory) {
            if isDirectory.boolValue {
                return gitPath
            } else {
                // .git is a file (worktree), read the gitdir path
                if let content = try? String(contentsOfFile: gitPath, encoding: .utf8) {
                    let lines = content.components(separatedBy: .newlines)
                    for line in lines {
                        if line.hasPrefix("gitdir: ") {
                            let gitdir = String(line.dropFirst("gitdir: ".count))
                            // Handle relative paths
                            if gitdir.hasPrefix("/") {
                                return gitdir
                            } else {
                                return (repoPath as NSString).appendingPathComponent(gitdir)
                            }
                        }
                    }
                }
            }
        }

        // Check if it's a bare repo
        let headPath = (repoPath as NSString).appendingPathComponent("HEAD")
        if fileManager.fileExists(atPath: headPath) {
            return repoPath
        }

        return nil
    }

    /// Runs `git fsck` to verify repository integrity.
    /// - Parameter repoPath: Path to the git repository
    /// - Returns: Verification result with errors and warnings
    public static func verify(repoPath: String) -> VerificationResult {
        let result = ProcessRunner.git(["fsck", "--no-progress"], in: repoPath)

        var errors: [String] = []
        var warnings: [String] = []

        // Parse output for errors and warnings
        let allOutput = result.stdout + "\n" + result.stderr
        let lines = allOutput.components(separatedBy: .newlines)

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }

            if trimmed.lowercased().contains("error") ||
                trimmed.contains("missing") ||
                trimmed.contains("broken") ||
                trimmed.contains("non-monotonic")
            {
                errors.append(trimmed)
            } else if trimmed.lowercased().contains("warning") ||
                trimmed.lowercased().contains("dangling")
            {
                warnings.append(trimmed)
            }
        }

        return VerificationResult(
            passed: result.success && errors.isEmpty,
            errors: errors,
            warnings: warnings,
            rawOutput: allOutput
        )
    }

    /// Quick check if the repository has pack index issues.
    /// - Parameter repoPath: Path to the git repository
    /// - Returns: `true` if non-monotonic index errors are detected
    public static func hasPackIndexIssues(at repoPath: String) -> Bool {
        let result = ProcessRunner.git(["fsck", "--no-progress"], in: repoPath)
        let output = result.stdout + result.stderr
        return output.contains("non-monotonic")
    }
}
