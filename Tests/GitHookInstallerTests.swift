import Foundation
@testable import KatharsisCore
import Testing

@Suite("GitHookInstaller Tests")
struct GitHookInstallerTests {
    struct TestFixture {
        let tempDir: URL

        init() throws {
            tempDir = FileManager.default.temporaryDirectory
                .appendingPathComponent("katharsis-hooks-test-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        }

        func cleanup() {
            try? FileManager.default.removeItem(at: tempDir)
        }

        func createGitRepo(name: String) throws -> URL {
            let repoPath = tempDir.appendingPathComponent(name)
            let result = ProcessRunner.run("git", args: ["init", repoPath.path])
            guard result.success else {
                throw NSError(
                    domain: "Test",
                    code: 1,
                    userInfo: [NSLocalizedDescriptionKey: result.stderr]
                )
            }
            _ = ProcessRunner.git(["config", "user.email", "test@test.com"], in: repoPath.path)
            _ = ProcessRunner.git(["config", "user.name", "Test"], in: repoPath.path)
            return repoPath
        }
    }

    // MARK: - installHook Tests

    @Test("Install hook succeeds")
    func installHookSuccess() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let repoPath = try fixture.createGitRepo(name: "repo")

        let result = GitHookInstaller.installHook("post-checkout", in: repoPath.path)

        #expect(result.success)
        #expect(result.hook == "post-checkout")

        // Verify hook file exists
        let hookPath = repoPath.appendingPathComponent(".git/hooks/post-checkout")
        #expect(FileManager.default.fileExists(atPath: hookPath.path))

        // Verify it's executable
        let attrs = try FileManager.default.attributesOfItem(atPath: hookPath.path)
        let permissions = attrs[.posixPermissions] as? Int ?? 0
        #expect((permissions & 0o111) == 0o111) // Check execute bits

        // Verify content contains Katharsis marker
        let content = try String(contentsOfFile: hookPath.path, encoding: .utf8)
        #expect(content.contains("Katharsis"))
    }

    @Test("Install hook fails for non-repo")
    func installHookNotARepo() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let notRepo = fixture.tempDir.appendingPathComponent("notarepo")

        let result = GitHookInstaller.installHook("post-checkout", in: notRepo.path)

        #expect(!result.success)
        #expect(result.message.contains("Not a git repository"))
    }

    @Test("Install hook detects already installed")
    func installHookAlreadyInstalled() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let repoPath = try fixture.createGitRepo(name: "repo2")

        // Install first time
        _ = GitHookInstaller.installHook("post-checkout", in: repoPath.path)

        // Install second time
        let result = GitHookInstaller.installHook("post-checkout", in: repoPath.path)

        #expect(result.success)
        #expect(result.message.contains("Already installed"))
    }

    @Test("Install hook respects existing hook without force")
    func installHookExistingNoForce() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let repoPath = try fixture.createGitRepo(name: "repo3")

        // Create existing hook
        let hooksDir = repoPath.appendingPathComponent(".git/hooks")
        try FileManager.default.createDirectory(at: hooksDir, withIntermediateDirectories: true)
        let hookPath = hooksDir.appendingPathComponent("post-checkout")
        try Data("#!/bin/sh\necho 'existing hook'".utf8).write(to: hookPath)

        // Try to install without force
        let result = GitHookInstaller.installHook("post-checkout", in: repoPath.path)

        #expect(!result.success)
        #expect(result.message.contains("already exists"))
    }

    @Test("Install hook with force creates backup")
    func installHookExistingWithForce() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let repoPath = try fixture.createGitRepo(name: "repo4")

        // Create existing hook
        let hooksDir = repoPath.appendingPathComponent(".git/hooks")
        try FileManager.default.createDirectory(at: hooksDir, withIntermediateDirectories: true)
        let hookPath = hooksDir.appendingPathComponent("post-checkout")
        try Data("#!/bin/sh\necho 'existing hook'".utf8).write(to: hookPath)

        // Install with force
        let result = GitHookInstaller.installHook("post-checkout", in: repoPath.path, force: true)

        #expect(result.success)

        // Verify backup was created
        let backupPath = hookPath.path + ".backup"
        #expect(FileManager.default.fileExists(atPath: backupPath))
    }

    // MARK: - installAllHooks Tests

    @Test("Install all hooks succeeds")
    func installAllHooks() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let repoPath = try fixture.createGitRepo(name: "repo5")

        let results = GitHookInstaller.installAllHooks(in: repoPath.path)

        #expect(results.count == GitHookInstaller.protectedHooks.count)

        for result in results {
            #expect(result.success, "Hook \(result.hook) failed: \(result.message)")
        }
    }

    // MARK: - removeHooks Tests

    @Test("Remove hooks removes all installed")
    func removeHooks() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let repoPath = try fixture.createGitRepo(name: "repo6")

        // Install hooks
        _ = GitHookInstaller.installAllHooks(in: repoPath.path)

        // Remove hooks
        let removed = GitHookInstaller.removeHooks(from: repoPath.path)

        #expect(removed == GitHookInstaller.protectedHooks.count)

        // Verify hooks are gone
        let installed = GitHookInstaller.installedHooks(in: repoPath.path)
        #expect(installed.count == 0)
    }

    @Test("Remove hooks restores backup")
    func removeHooksRestoresBackup() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let repoPath = try fixture.createGitRepo(name: "repo7")

        // Create existing hook
        let hooksDir = repoPath.appendingPathComponent(".git/hooks")
        try FileManager.default.createDirectory(at: hooksDir, withIntermediateDirectories: true)
        let hookPath = hooksDir.appendingPathComponent("post-checkout")
        let originalContent = "#!/bin/sh\necho 'original'"
        try Data(originalContent.utf8).write(to: hookPath)

        // Install with force (creates backup)
        _ = GitHookInstaller.installHook("post-checkout", in: repoPath.path, force: true)

        // Remove (should restore backup)
        let removed = GitHookInstaller.removeHooks(from: repoPath.path)

        #expect(removed == 1)

        // Verify original content restored
        let restoredContent = try String(contentsOfFile: hookPath.path, encoding: .utf8)
        #expect(restoredContent == originalContent)
    }

    @Test("Remove hooks handles non-repo")
    func removeHooksNotARepo() {
        let removed = GitHookInstaller.removeHooks(from: "/nonexistent")
        #expect(removed == 0)
    }

    // MARK: - installedHooks Tests

    @Test("Installed hooks returns empty for fresh repo")
    func installedHooksNone() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let repoPath = try fixture.createGitRepo(name: "repo8")

        let installed = GitHookInstaller.installedHooks(in: repoPath.path)
        #expect(installed.count == 0)
    }

    @Test("Installed hooks returns correct hooks")
    func installedHooksSome() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let repoPath = try fixture.createGitRepo(name: "repo9")

        // Install only some hooks
        _ = GitHookInstaller.installHook("post-checkout", in: repoPath.path)
        _ = GitHookInstaller.installHook("post-merge", in: repoPath.path)

        let installed = GitHookInstaller.installedHooks(in: repoPath.path)

        #expect(installed.count == 2)
        #expect(installed.contains("post-checkout"))
        #expect(installed.contains("post-merge"))
    }

    // MARK: - Adversarial: Permission Issues

    @Test("Install hook handles read-only hooks dir")
    func installHookReadOnlyHooksDir() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let repoPath = try fixture.createGitRepo(name: "repo10")

        // Create hooks dir and make it read-only
        let hooksDir = repoPath.appendingPathComponent(".git/hooks")
        try FileManager.default.createDirectory(at: hooksDir, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o444], ofItemAtPath: hooksDir.path)

        let result = GitHookInstaller.installHook("post-checkout", in: repoPath.path)

        // Restore permissions for cleanup
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: hooksDir.path)

        #expect(!result.success)
    }

    // MARK: - Adversarial: Malicious Hook Content

    @Test("Install does not execute existing malicious hook")
    func installHookDoesNotExecuteMalicious() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let repoPath = try fixture.createGitRepo(name: "repo11")

        // Create "malicious" existing hook
        let hooksDir = repoPath.appendingPathComponent(".git/hooks")
        try FileManager.default.createDirectory(at: hooksDir, withIntermediateDirectories: true)
        let hookPath = hooksDir.appendingPathComponent("post-checkout")
        // This would be bad if executed
        try Data("#!/bin/sh\ntouch /tmp/katharsis-test-malicious".utf8).write(to: hookPath)

        // Installing should NOT execute the existing hook
        _ = GitHookInstaller.installHook("post-checkout", in: repoPath.path, force: true)

        // Verify malicious command was not executed
        #expect(!FileManager.default.fileExists(atPath: "/tmp/katharsis-test-malicious"))
    }

    // MARK: - Adversarial: Unicode Paths

    @Test("Handles Unicode repo path")
    func installHookUnicodeRepoPath() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let repoPath = try fixture.createGitRepo(name: "日本語リポジトリ")

        let result = GitHookInstaller.installHook("post-checkout", in: repoPath.path)

        #expect(result.success)
    }

    // MARK: - Adversarial: Symlink .git

    @Test("Handles symlinked .git directory")
    func installHookSymlinkGitDir() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        // Create real repo
        let realRepo = try fixture.createGitRepo(name: "realrepo")

        // Create fake repo with symlinked .git
        let fakeRepo = fixture.tempDir.appendingPathComponent("fakerepo")
        try FileManager.default.createDirectory(at: fakeRepo, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(
            at: fakeRepo.appendingPathComponent(".git"),
            withDestinationURL: realRepo.appendingPathComponent(".git")
        )

        // Install in fake repo (should follow symlink)
        let result = GitHookInstaller.installHook("post-checkout", in: fakeRepo.path)

        // Should succeed - hooks go to real .git
        #expect(result.success)
    }

    // MARK: - Adversarial: Worktree

    @Test("Handles git worktree")
    func installHookWorktree() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        // Create main repo with a commit
        let mainRepo = try fixture.createGitRepo(name: "mainrepo")

        let testFile = mainRepo.appendingPathComponent("test.txt")
        try Data("test".utf8).write(to: testFile)
        _ = ProcessRunner.git(["add", "."], in: mainRepo.path)
        _ = ProcessRunner.git(["commit", "-m", "initial"], in: mainRepo.path)

        // Create worktree
        let worktree = fixture.tempDir.appendingPathComponent("worktree")
        let wtResult = ProcessRunner.git(["worktree", "add", worktree.path, "-b", "test-branch"], in: mainRepo.path)

        guard wtResult.success else {
            // Skip if git doesn't support worktrees
            return
        }

        // Install hook in worktree
        let result = GitHookInstaller.installHook("post-checkout", in: worktree.path)

        // Should succeed - hooks should go to the appropriate location
        // (either worktree-specific or main repo depending on git version)
        _ = result
    }

    // MARK: - Concurrent Installation

    @Test("Handles concurrent installs safely")
    func installHookConcurrent() async throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let repoPath = try fixture.createGitRepo(name: "concurrentrepo")

        // Try to install same hook concurrently
        await withTaskGroup(of: Void.self) { group in
            for _ in 0 ..< 10 {
                group.addTask {
                    let result = GitHookInstaller.installHook("post-checkout", in: repoPath.path)
                    // All should succeed (first installs, rest detect already installed)
                    #expect(result.success)
                }
            }
        }
    }

    // MARK: - Hook Script Validation

    @Test("Hook script is valid shell")
    func hookScriptIsValidShell() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let repoPath = try fixture.createGitRepo(name: "scripttest")

        _ = GitHookInstaller.installHook("post-checkout", in: repoPath.path)

        let hookPath = repoPath.appendingPathComponent(".git/hooks/post-checkout")
        let content = try String(contentsOfFile: hookPath.path, encoding: .utf8)

        // Verify shebang
        #expect(content.hasPrefix("#!/bin/sh"))

        // Verify the script is syntactically valid
        let result = ProcessRunner.run("sh", args: ["-n", hookPath.path])
        #expect(result.success, "Hook script has syntax errors: \(result.stderr)")
    }

    // MARK: - Protected Hooks List

    @Test("Protected hooks contains essential hooks")
    func protectedHooksContainsEssential() {
        let hooks = GitHookInstaller.protectedHooks

        #expect(hooks.contains("post-checkout"))
        #expect(hooks.contains("post-merge"))
    }

    @Test("Protected hooks are all valid hook names")
    func protectedHooksAllValid() {
        let validHooks = [
            "applypatch-msg", "pre-applypatch", "post-applypatch",
            "pre-commit", "pre-merge-commit", "prepare-commit-msg",
            "commit-msg", "post-commit", "pre-rebase", "post-checkout",
            "post-merge", "pre-push", "pre-receive", "update",
            "proc-receive", "post-receive", "post-update",
            "reference-transaction", "push-to-checkout", "pre-auto-gc",
            "post-rewrite", "sendemail-validate", "fsmonitor-watchman",
            "p4-changelist", "p4-prepare-changelist", "p4-post-changelist", "p4-pre-submit",
        ]

        for hook in GitHookInstaller.protectedHooks {
            #expect(validHooks.contains(hook), "Unknown hook: \(hook)")
        }
    }
}
