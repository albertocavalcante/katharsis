import Foundation

/// Executes shell commands and captures output.
public enum ProcessRunner {
    /// Result of a process execution.
    public struct Result {
        public let exitCode: Int32
        public let stdout: String
        public let stderr: String

        public var success: Bool { exitCode == 0 }

        public init(exitCode: Int32, stdout: String, stderr: String) {
            self.exitCode = exitCode
            self.stdout = stdout
            self.stderr = stderr
        }
    }

    /// Runs a command with arguments.
    /// - Parameters:
    ///   - command: The command to run (e.g., "git")
    ///   - args: Arguments to pass to the command
    ///   - workingDirectory: Optional working directory for the command
    /// - Returns: Result containing exit code, stdout, and stderr
    public static func run(_ command: String, args: [String], workingDirectory: String? = nil) -> Result {
        let process = Process()
        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()

        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = [command] + args
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        if let workingDirectory {
            process.currentDirectoryURL = URL(fileURLWithPath: workingDirectory)
        }

        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            return Result(
                exitCode: -1,
                stdout: "",
                stderr: "Failed to run process: \(error.localizedDescription)"
            )
        }

        let stdoutData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
        let stderrData = stderrPipe.fileHandleForReading.readDataToEndOfFile()

        let stdout = String(data: stdoutData, encoding: .utf8) ?? ""
        let stderr = String(data: stderrData, encoding: .utf8) ?? ""

        return Result(
            exitCode: process.terminationStatus,
            stdout: stdout.trimmingCharacters(in: .whitespacesAndNewlines),
            stderr: stderr.trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }

    /// Convenience method to run git commands.
    /// - Parameters:
    ///   - args: Git subcommand and arguments
    ///   - repoPath: Path to the git repository
    /// - Returns: Result of the git command
    public static func git(_ args: [String], in repoPath: String) -> Result {
        run("git", args: args, workingDirectory: repoPath)
    }
}
