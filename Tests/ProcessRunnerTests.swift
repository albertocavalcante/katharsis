import Foundation
@testable import KatharsisCore
import Testing

@Suite("ProcessRunner Tests")
struct ProcessRunnerTests {
    // MARK: - Basic Functionality

    @Test("Runs simple echo command")
    func simpleCommand() {
        let result = ProcessRunner.run("echo", args: ["hello"])

        #expect(result.success)
        #expect(result.exitCode == 0)
        #expect(result.stdout == "hello")
        #expect(result.stderr == "")
    }

    @Test("Runs command with multiple args")
    func commandWithMultipleArgs() {
        let result = ProcessRunner.run("echo", args: ["hello", "world"])

        #expect(result.success)
        #expect(result.stdout == "hello world")
    }

    @Test("Captures stderr")
    func commandWithStderr() {
        let result = ProcessRunner.run("ls", args: ["/nonexistent/path/12345"])

        #expect(!result.success)
        #expect(result.exitCode != 0)
        #expect(!result.stderr.isEmpty)
    }

    @Test("Uses working directory")
    func workingDirectory() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("katharsis-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let result = ProcessRunner.run("pwd", args: [], workingDirectory: tempDir.path)

        #expect(result.success)
        #expect(result.stdout.contains(tempDir.lastPathComponent))
    }

    @Test("Handles non-existent command")
    func nonExistentCommand() {
        let result = ProcessRunner.run("nonexistent_command_12345", args: [])

        #expect(!result.success)
        // Exit code 127 = command not found (from /usr/bin/env)
        #expect(result.exitCode == 127)
        #expect(result.stderr.contains("No such file or directory"))
    }

    // MARK: - Git Helper

    @Test("Git version command")
    func gitVersion() throws {
        let tempDir = FileManager.default.temporaryDirectory
        let result = ProcessRunner.git(["--version"], in: tempDir.path)

        #expect(result.success)
        #expect(result.stdout.contains("git version"))
    }

    // MARK: - Adversarial: Command Injection

    @Test("Prevents command injection with semicolon")
    func commandInjectionSemicolon() {
        let result = ProcessRunner.run("echo", args: ["hello; rm -rf /"])

        #expect(result.success)
        #expect(result.stdout.contains(";"))
    }

    @Test("Prevents backtick injection")
    func backtickInjection() {
        let result = ProcessRunner.run("echo", args: ["`whoami`"])

        #expect(result.success)
        #expect(result.stdout.contains("`"))
    }

    @Test("Prevents dollar injection")
    func dollarInjection() {
        let result = ProcessRunner.run("echo", args: ["$(whoami)"])

        #expect(result.success)
        #expect(result.stdout.contains("$"))
    }

    @Test("Prevents pipe injection")
    func pipeInjection() {
        let result = ProcessRunner.run("echo", args: ["hello | cat"])

        #expect(result.success)
        #expect(result.stdout == "hello | cat")
    }

    // MARK: - Adversarial: Special Characters

    @Test("Handles Unicode args")
    func unicodeArgs() {
        let result = ProcessRunner.run("echo", args: ["日本語", "🎉"])

        #expect(result.success)
        #expect(result.stdout.contains("日本語"))
        #expect(result.stdout.contains("🎉"))
    }

    @Test("Handles empty args")
    func emptyArgs() {
        let result = ProcessRunner.run("echo", args: ["", "hello", ""])

        #expect(result.success)
    }

    @Test("Handles quotes in args")
    func quotesInArgs() {
        let result = ProcessRunner.run("echo", args: ["\"quoted\"", "'single'"])

        #expect(result.success)
        #expect(result.stdout.contains("\""))
        #expect(result.stdout.contains("'"))
    }

    // MARK: - Adversarial: Path Issues

    @Test("Handles non-existent working directory")
    func nonexistentWorkingDirectory() {
        let result = ProcessRunner.run("pwd", args: [], workingDirectory: "/nonexistent/path")

        #expect(!result.success)
    }

    @Test("Handles path with spaces")
    func pathWithSpaces() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("katharsis-test-\(UUID().uuidString)")
        let spacePath = tempDir.appendingPathComponent("path with spaces")
        try FileManager.default.createDirectory(at: spacePath, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let result = ProcessRunner.run("pwd", args: [], workingDirectory: spacePath.path)

        #expect(result.success)
        #expect(result.stdout.contains("path with spaces"))
    }

    // MARK: - Result Properties

    @Test("Result success property")
    func resultSuccess() {
        let successResult = ProcessRunner.Result(exitCode: 0, stdout: "out", stderr: "")
        #expect(successResult.success)

        let failResult = ProcessRunner.Result(exitCode: 1, stdout: "", stderr: "error")
        #expect(!failResult.success)

        let negativeResult = ProcessRunner.Result(exitCode: -1, stdout: "", stderr: "")
        #expect(!negativeResult.success)
    }
}
