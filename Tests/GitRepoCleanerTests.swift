import Foundation
@testable import KatharsisCore
import Testing

@Suite("GitRepoCleaner Tests")
struct GitRepoCleanerTests {
    struct TestFixture {
        let tempDir: URL

        init() throws {
            tempDir = FileManager.default.temporaryDirectory
                .appendingPathComponent("katharsis-cleaner-test-\(UUID().uuidString)")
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

        func addCommit(to repoPath: URL, filename: String = "test.txt") throws {
            let testFile = repoPath.appendingPathComponent(filename)
            try Data("content-\(UUID().uuidString)".utf8).write(to: testFile)
            _ = ProcessRunner.git(["add", "."], in: repoPath.path)
            _ = ProcessRunner.git(["commit", "-m", "commit"], in: repoPath.path)
        }

        func createAppleDoubleInPack(repoPath: URL, filename: String = "._pack-test.idx") throws -> URL {
            // Use separate appendPathComponent calls to avoid issues with "/" in path
            let packDir = repoPath
                .appendingPathComponent(".git")
                .appendingPathComponent("objects")
                .appendingPathComponent("pack")
            try FileManager.default.createDirectory(at: packDir, withIntermediateDirectories: true)

            let appleDouble = packDir.appendingPathComponent(filename)
            var data = Data()
            data.append(contentsOf: [0x00, 0x05, 0x16, 0x07]) // Magic
            data.append(contentsOf: [0x00, 0x02, 0x00, 0x00]) // Version
            data.append(contentsOf: Array(repeating: UInt8(0), count: 100))
            try data.write(to: appleDouble)

            return appleDouble
        }
    }

    // MARK: - findCorruptedPackFiles Tests

    @Test("No corrupted files in clean repo")
    func findCorruptedPackFilesNoCorruption() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let repoPath = try fixture.createGitRepo(name: "cleanrepo")
        try fixture.addCommit(to: repoPath)

        let corrupted = GitRepoCleaner.findCorruptedPackFiles(in: repoPath.path)
        #expect(corrupted.count == 0)
    }

    @Test("Finds corrupted AppleDouble file")
    func findCorruptedPackFilesWithCorruption() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let repoPath = try fixture.createGitRepo(name: "corruptedrepo")
        try fixture.addCommit(to: repoPath)
        let appleDouble = try fixture.createAppleDoubleInPack(repoPath: repoPath)

        let corrupted = GitRepoCleaner.findCorruptedPackFiles(in: repoPath.path)
        #expect(corrupted.count == 1)
        #expect(corrupted.first == appleDouble.path)
    }

    @Test("Finds multiple corrupted files")
    func findCorruptedPackFilesMultiple() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let repoPath = try fixture.createGitRepo(name: "multicorrupt")
        try fixture.addCommit(to: repoPath)

        _ = try fixture.createAppleDoubleInPack(repoPath: repoPath, filename: "._pack-1.idx")
        _ = try fixture.createAppleDoubleInPack(repoPath: repoPath, filename: "._pack-2.idx")
        _ = try fixture.createAppleDoubleInPack(repoPath: repoPath, filename: "._pack-3.pack")

        let corrupted = GitRepoCleaner.findCorruptedPackFiles(in: repoPath.path)
        #expect(corrupted.count == 3)
    }

    @Test("Returns empty for non-repo")
    func findCorruptedPackFilesNotARepo() {
        let corrupted = GitRepoCleaner.findCorruptedPackFiles(in: "/nonexistent")
        #expect(corrupted.count == 0)
    }

    // MARK: - Adversarial: Fake AppleDouble in Pack

    @Test("Ignores fake AppleDouble with wrong magic")
    func findCorruptedPackFilesFakeAppleDouble() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let repoPath = try fixture.createGitRepo(name: "fakecorrupt")

        // Create file with ._ prefix but wrong magic
        let packDir = repoPath.appendingPathComponent(".git/objects/pack")
        try FileManager.default.createDirectory(at: packDir, withIntermediateDirectories: true)
        let fakeFile = packDir.appendingPathComponent("._fake.idx")
        try Data([0xDE, 0xAD, 0xBE, 0xEF]).write(to: fakeFile)

        let corrupted = GitRepoCleaner.findCorruptedPackFiles(in: repoPath.path)
        #expect(corrupted.count == 0) // Should not detect fake
    }

    // MARK: - fix Tests

    @Test("Fix clean repo succeeds with no changes")
    func fixCleanRepo() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let repoPath = try fixture.createGitRepo(name: "fixclean")
        try fixture.addCommit(to: repoPath)

        let result = GitRepoCleaner.fix(repoPath: repoPath.path)

        #expect(result.success)
        #expect(result.filesFound.count == 0)
        #expect(result.filesCleaned == 0)
        #expect(result.error == nil)
    }

    @Test("Fix corrupted repo removes AppleDouble")
    func fixCorruptedRepo() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let repoPath = try fixture.createGitRepo(name: "fixcorrupted")
        try fixture.addCommit(to: repoPath)
        let appleDouble = try fixture.createAppleDoubleInPack(repoPath: repoPath)

        // Verify file exists
        #expect(FileManager.default.fileExists(atPath: appleDouble.path))

        let result = GitRepoCleaner.fix(repoPath: repoPath.path, moveToTrash: false)

        #expect(result.success)
        #expect(result.filesFound.count == 1)
        #expect(result.filesCleaned == 1)
        #expect(!FileManager.default.fileExists(atPath: appleDouble.path))
    }

    @Test("Dry run doesn't delete files")
    func fixDryRun() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let repoPath = try fixture.createGitRepo(name: "fixdryrun")
        try fixture.addCommit(to: repoPath)
        let appleDouble = try fixture.createAppleDoubleInPack(repoPath: repoPath)

        let result = GitRepoCleaner.fix(repoPath: repoPath.path, dryRun: true)

        #expect(result.filesFound.count == 1)
        #expect(result.filesCleaned == 0) // Dry run doesn't clean
        // File should still exist
        #expect(FileManager.default.fileExists(atPath: appleDouble.path))
    }

    @Test("Fix fails for non-repo")
    func fixNotARepo() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let notRepo = fixture.tempDir.appendingPathComponent("notarepo")

        let result = GitRepoCleaner.fix(repoPath: notRepo.path)

        #expect(!result.success)
        #expect(result.error != nil)
        #expect(result.error!.contains("Not a git repository"))
    }

    // MARK: - Adversarial: Permission Issues

    @Test("Handles read-only pack directory")
    func fixReadOnlyPackDir() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let repoPath = try fixture.createGitRepo(name: "readonlypack")
        try fixture.addCommit(to: repoPath)
        let appleDouble = try fixture.createAppleDoubleInPack(repoPath: repoPath)

        // Make pack directory read-only (0o555 = read+execute but no write)
        // Note: execute permission is needed to access directory contents
        let packDir = repoPath.appendingPathComponent(".git/objects/pack")
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: packDir.path)

        let result = GitRepoCleaner.fix(repoPath: repoPath.path, moveToTrash: false)

        // Restore permissions for cleanup
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: packDir.path)

        // Should find files but fail to clean some
        #expect(result.filesFound.count == 1)
        // File should still exist (couldn't delete due to permissions)
        #expect(FileManager.default.fileExists(atPath: appleDouble.path))
    }

    // MARK: - scanWorkspace Tests

    @Test("Returns empty for workspace with no repos")
    func scanWorkspaceNoRepos() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let workspace = fixture.tempDir.appendingPathComponent("emptyworkspace")
        try FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: true)

        let results = GitRepoCleaner.scanWorkspace(at: workspace.path)
        #expect(results.count == 0)
    }

    @Test("Finds multiple corrupted repos")
    func scanWorkspaceMultipleRepos() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let workspace = fixture.tempDir.appendingPathComponent("workspace")
        try FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: true)

        // Create 3 repos, corrupt 2
        for i in 0 ..< 3 {
            let repoPath = workspace.appendingPathComponent("repo\(i)")
            let result = ProcessRunner.run("git", args: ["init", repoPath.path])
            guard result.success else { continue }
            _ = ProcessRunner.git(["config", "user.email", "test@test.com"], in: repoPath.path)
            _ = ProcessRunner.git(["config", "user.name", "Test"], in: repoPath.path)

            let testFile = repoPath.appendingPathComponent("test.txt")
            try Data("content".utf8).write(to: testFile)
            _ = ProcessRunner.git(["add", "."], in: repoPath.path)
            _ = ProcessRunner.git(["commit", "-m", "test"], in: repoPath.path)

            if i < 2 {
                _ = try fixture.createAppleDoubleInPack(repoPath: repoPath)
            }
        }

        let results = GitRepoCleaner.scanWorkspace(at: workspace.path)
        #expect(results.count == 2) // Only corrupted ones
    }

    @Test("Stops at nested git repos")
    func scanWorkspaceNestedRepos() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let workspace = fixture.tempDir.appendingPathComponent("nestedworkspace")

        // Create nested structure
        let outer = workspace.appendingPathComponent("outer")
        let inner = outer.appendingPathComponent("inner")

        // Create outer repo
        _ = ProcessRunner.run("git", args: ["init", outer.path])
        _ = ProcessRunner.git(["config", "user.email", "test@test.com"], in: outer.path)
        _ = ProcessRunner.git(["config", "user.name", "Test"], in: outer.path)
        let outerFile = outer.appendingPathComponent("test.txt")
        try Data("outer".utf8).write(to: outerFile)
        _ = ProcessRunner.git(["add", "."], in: outer.path)
        _ = ProcessRunner.git(["commit", "-m", "outer"], in: outer.path)
        _ = try fixture.createAppleDoubleInPack(repoPath: outer)

        // Create inner repo (nested git repos)
        _ = ProcessRunner.run("git", args: ["init", inner.path])
        _ = ProcessRunner.git(["config", "user.email", "test@test.com"], in: inner.path)
        _ = ProcessRunner.git(["config", "user.name", "Test"], in: inner.path)
        let innerFile = inner.appendingPathComponent("test.txt")
        try Data("inner".utf8).write(to: innerFile)
        _ = ProcessRunner.git(["add", "."], in: inner.path)
        _ = ProcessRunner.git(["commit", "-m", "inner"], in: inner.path)
        _ = try fixture.createAppleDoubleInPack(repoPath: inner)

        let results = GitRepoCleaner.scanWorkspace(at: workspace.path)
        // Should find outer but not recurse into it to find inner
        // (once we find a git repo, we don't scan inside it)
        #expect(results.count == 1)
    }

    @Test("Respects max depth")
    func scanWorkspaceMaxDepth() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let workspace = fixture.tempDir.appendingPathComponent("deepworkspace")

        // Create deep nested structure
        var currentPath = workspace
        for i in 0 ..< 10 {
            currentPath = currentPath.appendingPathComponent("level\(i)")
        }

        _ = ProcessRunner.run("git", args: ["init", currentPath.path])
        _ = ProcessRunner.git(["config", "user.email", "test@test.com"], in: currentPath.path)
        _ = ProcessRunner.git(["config", "user.name", "Test"], in: currentPath.path)
        let testFile = currentPath.appendingPathComponent("test.txt")
        try Data("deep".utf8).write(to: testFile)
        _ = ProcessRunner.git(["add", "."], in: currentPath.path)
        _ = ProcessRunner.git(["commit", "-m", "deep"], in: currentPath.path)
        _ = try fixture.createAppleDoubleInPack(repoPath: currentPath)

        // With default maxDepth of 5, should not find it
        let results = GitRepoCleaner.scanWorkspace(at: workspace.path, maxDepth: 5)
        #expect(results.count == 0)

        // With higher maxDepth, should find it
        let deepResults = GitRepoCleaner.scanWorkspace(at: workspace.path, maxDepth: 15)
        #expect(deepResults.count == 1)
    }

    // MARK: - Adversarial: Symlink Attacks

    @Test("Handles symlink loops without hanging")
    func scanWorkspaceSymlinkLoop() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let workspace = fixture.tempDir.appendingPathComponent("symlinkworkspace")
        try FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: true)

        // Create symlink loop
        let dir1 = workspace.appendingPathComponent("dir1")
        let dir2 = workspace.appendingPathComponent("dir2")
        try FileManager.default.createDirectory(at: dir1, withIntermediateDirectories: true)

        try FileManager.default.createSymbolicLink(
            atPath: dir2.path,
            withDestinationPath: dir1.path
        )
        try FileManager.default.createSymbolicLink(
            atPath: dir1.appendingPathComponent("loop").path,
            withDestinationPath: dir2.path
        )

        // Should not hang or crash
        let results = GitRepoCleaner.scanWorkspace(at: workspace.path)
        _ = results // Don't care about result, just that it completes
    }

    @Test("Handles symlinks to outside workspace")
    func scanWorkspaceSymlinkToOutside() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let workspace = fixture.tempDir.appendingPathComponent("symlinkoutside")
        try FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: true)

        // Create repo outside workspace
        let outsideRepo = fixture.tempDir.appendingPathComponent("outsiderepo")
        _ = ProcessRunner.run("git", args: ["init", outsideRepo.path])
        _ = ProcessRunner.git(["config", "user.email", "test@test.com"], in: outsideRepo.path)
        _ = ProcessRunner.git(["config", "user.name", "Test"], in: outsideRepo.path)
        let testFile = outsideRepo.appendingPathComponent("test.txt")
        try Data("outside".utf8).write(to: testFile)
        _ = ProcessRunner.git(["add", "."], in: outsideRepo.path)
        _ = ProcessRunner.git(["commit", "-m", "outside"], in: outsideRepo.path)
        _ = try fixture.createAppleDoubleInPack(repoPath: outsideRepo)

        // Symlink from workspace to outside
        let symlink = workspace.appendingPathComponent("linkedrepo")
        try FileManager.default.createSymbolicLink(at: symlink, withDestinationURL: outsideRepo)

        // Should handle symlinks (implementation may or may not follow them)
        let results = GitRepoCleaner.scanWorkspace(at: workspace.path)
        // Either finds it or doesn't, but shouldn't crash
        _ = results
    }

    // MARK: - fixWorkspace Tests

    @Test("Fixes multiple corrupted repos")
    func fixWorkspaceMultipleRepos() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let workspace = fixture.tempDir.appendingPathComponent("fixworkspace")
        try FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: true)

        var appleDoubles: [URL] = []
        for i in 0 ..< 3 {
            let repoPath = workspace.appendingPathComponent("repo\(i)")
            _ = ProcessRunner.run("git", args: ["init", repoPath.path])
            _ = ProcessRunner.git(["config", "user.email", "test@test.com"], in: repoPath.path)
            _ = ProcessRunner.git(["config", "user.name", "Test"], in: repoPath.path)
            let testFile = repoPath.appendingPathComponent("test.txt")
            try Data("content".utf8).write(to: testFile)
            _ = ProcessRunner.git(["add", "."], in: repoPath.path)
            _ = ProcessRunner.git(["commit", "-m", "test"], in: repoPath.path)
            let ad = try fixture.createAppleDoubleInPack(repoPath: repoPath)
            appleDoubles.append(ad)
        }

        let results = GitRepoCleaner.fixWorkspace(at: workspace.path, moveToTrash: false)

        #expect(results.count == 3)
        for result in results {
            #expect(result.success)
            #expect(result.filesCleaned == 1)
        }

        // All AppleDouble files should be gone
        for ad in appleDoubles {
            #expect(!FileManager.default.fileExists(atPath: ad.path))
        }
    }

    @Test("Fix workspace dry run preserves files")
    func fixWorkspaceDryRun() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let workspace = fixture.tempDir.appendingPathComponent("fixworkspacedry")
        try FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: true)

        let repoPath = workspace.appendingPathComponent("repo")
        _ = ProcessRunner.run("git", args: ["init", repoPath.path])
        _ = ProcessRunner.git(["config", "user.email", "test@test.com"], in: repoPath.path)
        _ = ProcessRunner.git(["config", "user.name", "Test"], in: repoPath.path)
        let testFile = repoPath.appendingPathComponent("test.txt")
        try Data("content".utf8).write(to: testFile)
        _ = ProcessRunner.git(["add", "."], in: repoPath.path)
        _ = ProcessRunner.git(["commit", "-m", "test"], in: repoPath.path)
        let appleDouble = try fixture.createAppleDoubleInPack(repoPath: repoPath)

        let results = GitRepoCleaner.fixWorkspace(at: workspace.path, dryRun: true)

        #expect(results.count == 1)
        // File should still exist (dry run)
        #expect(FileManager.default.fileExists(atPath: appleDouble.path))
    }

    // MARK: - Adversarial: Concurrent Fixes

    @Test("Handles concurrent fixes safely")
    func fixConcurrent() async throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let repoPath = try fixture.createGitRepo(name: "concurrentfix")
        try fixture.addCommit(to: repoPath)
        _ = try fixture.createAppleDoubleInPack(repoPath: repoPath)

        // Run 5 concurrent fixes
        await withTaskGroup(of: Void.self) { group in
            for _ in 0 ..< 5 {
                group.addTask {
                    let result = GitRepoCleaner.fix(repoPath: repoPath.path, moveToTrash: false)
                    // All should succeed (some might find 0 files if another task cleaned first)
                    #expect(result.error == nil)
                }
            }
        }
    }

    // MARK: - Adversarial: Special Filenames

    @Test("Handles special characters in filenames")
    func fixAppleDoubleWithSpecialChars() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let repoPath = try fixture.createGitRepo(name: "specialchars")
        try fixture.addCommit(to: repoPath)

        // Create AppleDouble with unicode name
        let packDir = repoPath.appendingPathComponent(".git/objects/pack")
        try FileManager.default.createDirectory(at: packDir, withIntermediateDirectories: true)

        let specialNames = [
            "._pack-日本語.idx",
            "._pack with spaces.idx",
            "._pack'quotes\".idx",
        ]

        for name in specialNames {
            let file = packDir.appendingPathComponent(name)
            var data = Data([0x00, 0x05, 0x16, 0x07])
            try data.write(to: file)
        }

        let result = GitRepoCleaner.fix(repoPath: repoPath.path, moveToTrash: false)

        #expect(result.filesFound.count == 3)
        #expect(result.filesCleaned == 3)
    }

    // MARK: - GitRepoCleanResult Tests

    @Test("Result summary is correct")
    func gitRepoCleanResultSummary() {
        let successResult = GitRepoCleanResult(
            repoPath: "/path/to/repo",
            filesFound: ["file1", "file2"],
            filesCleaned: 2,
            verification: GitVerifier.VerificationResult(passed: true, errors: [], warnings: [], rawOutput: ""),
            error: nil
        )

        #expect(successResult.success)
        #expect(successResult.summary.contains("2"))
        #expect(successResult.summary.contains("verified OK"))

        let errorResult = GitRepoCleanResult(
            repoPath: "/path/to/repo",
            filesFound: [],
            filesCleaned: 0,
            verification: nil,
            error: "Some error"
        )

        #expect(!errorResult.success)
        #expect(errorResult.summary.contains("Error"))
    }
}
