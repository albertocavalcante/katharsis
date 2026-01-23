import Foundation
@testable import KatharsisCore
import Testing

@Suite("GitVerifier Tests")
struct GitVerifierTests {
    struct TestFixture {
        let tempDir: URL

        init() throws {
            tempDir = FileManager.default.temporaryDirectory
                .appendingPathComponent("katharsis-git-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        }

        func cleanup() {
            try? FileManager.default.removeItem(at: tempDir)
        }

        func createGitRepo(name: String) throws -> URL {
            let repoPath = tempDir.appendingPathComponent(name)
            let result = ProcessRunner.run("git", args: ["init", repoPath.path])
            guard result.success else {
                throw NSError(domain: "Test", code: 1, userInfo: [NSLocalizedDescriptionKey: result.stderr])
            }
            _ = ProcessRunner.git(["config", "user.email", "test@test.com"], in: repoPath.path)
            _ = ProcessRunner.git(["config", "user.name", "Test"], in: repoPath.path)
            return repoPath
        }
    }

    // MARK: - isGitRepository Tests

    @Test("Detects valid git repository")
    func isGitRepositoryValid() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let repoPath = try fixture.createGitRepo(name: "validrepo")
        #expect(GitVerifier.isGitRepository(at: repoPath.path))
    }

    @Test("Rejects non-repository directory")
    func isGitRepositoryNotRepo() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let notRepo = fixture.tempDir.appendingPathComponent("notarepo")
        try FileManager.default.createDirectory(at: notRepo, withIntermediateDirectories: true)

        #expect(!GitVerifier.isGitRepository(at: notRepo.path))
    }

    @Test("Rejects non-existent path")
    func isGitRepositoryNonexistent() {
        #expect(!GitVerifier.isGitRepository(at: "/nonexistent/path"))
    }

    @Test("Rejects file instead of directory")
    func isGitRepositoryFile() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let filePath = fixture.tempDir.appendingPathComponent("afile.txt")
        try Data("hello".utf8).write(to: filePath)

        #expect(!GitVerifier.isGitRepository(at: filePath.path))
    }

    // MARK: - findGitDir Tests

    @Test("Finds .git directory in normal repo")
    func findGitDirNormalRepo() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let repoPath = try fixture.createGitRepo(name: "normalrepo")

        let gitDir = GitVerifier.findGitDir(at: repoPath.path)
        #expect(gitDir != nil)
        #expect(gitDir!.hasSuffix(".git"))
    }

    @Test("Returns nil for non-repository")
    func findGitDirNotRepo() {
        let gitDir = GitVerifier.findGitDir(at: "/tmp")
        #expect(gitDir == nil)
    }

    // MARK: - verify Tests

    @Test("Verifies clean repository")
    func verifyCleanRepo() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let repoPath = try fixture.createGitRepo(name: "cleanrepo")

        // Add a commit
        let testFile = repoPath.appendingPathComponent("test.txt")
        try Data("hello".utf8).write(to: testFile)
        _ = ProcessRunner.git(["add", "."], in: repoPath.path)
        _ = ProcessRunner.git(["commit", "-m", "test"], in: repoPath.path)

        let result = GitVerifier.verify(repoPath: repoPath.path)
        #expect(result.passed)
        #expect(result.errors.isEmpty)
    }

    @Test("Handles non-existent path")
    func verifyNonexistentPath() {
        let result = GitVerifier.verify(repoPath: "/nonexistent/repo")
        #expect(!result.passed)
    }

    // MARK: - Adversarial: Unicode Paths

    @Test("Handles Unicode repo path")
    func verifyUnicodeRepoPath() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let repoPath = try fixture.createGitRepo(name: "リポジトリ")

        let testFile = repoPath.appendingPathComponent("テスト.txt")
        try Data("こんにちは".utf8).write(to: testFile)
        _ = ProcessRunner.git(["add", "."], in: repoPath.path)
        _ = ProcessRunner.git(["commit", "-m", "日本語コミット"], in: repoPath.path)

        let result = GitVerifier.verify(repoPath: repoPath.path)
        #expect(result.passed)
    }

    // MARK: - Adversarial: Path with Spaces

    @Test("Handles path with spaces")
    func verifyPathWithSpaces() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let repoPath = try fixture.createGitRepo(name: "repo with spaces")

        let testFile = repoPath.appendingPathComponent("file with spaces.txt")
        try Data("test".utf8).write(to: testFile)
        _ = ProcessRunner.git(["add", "."], in: repoPath.path)
        _ = ProcessRunner.git(["commit", "-m", "test"], in: repoPath.path)

        let result = GitVerifier.verify(repoPath: repoPath.path)
        #expect(result.passed)
    }

    // MARK: - hasPackIndexIssues Tests

    @Test("No pack index issues in clean repo")
    func hasPackIndexIssuesCleanRepo() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let repoPath = try fixture.createGitRepo(name: "cleanpackrepo")

        #expect(!GitVerifier.hasPackIndexIssues(at: repoPath.path))
    }
}
