import Foundation
@testable import KatharsisCore
import Testing

@Suite("Cleaner Tests")
struct CleanerTests {
    struct TestFixture {
        let tempDir: URL

        init() throws {
            tempDir = FileManager.default.temporaryDirectory
                .appendingPathComponent("katharsis-cleaner-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        }

        func cleanup() {
            try? FileManager.default.removeItem(at: tempDir)
        }

        func createAppleDouble(name: String) throws -> URL {
            let path = tempDir.appendingPathComponent(name)
            var data = Data()
            data.append(contentsOf: [0x00, 0x05, 0x16, 0x07])
            data.append(contentsOf: [0x00, 0x02, 0x00, 0x00])
            try data.write(to: path)
            return path
        }
    }

    // MARK: - clean() Tests

    @Test("Cleans single file")
    func cleanSingleFile() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let file = try fixture.createAppleDouble(name: "._testfile")
        #expect(FileManager.default.fileExists(atPath: file.path))

        let result = Cleaner.clean(path: file.path, moveToTrash: false)

        #expect(result)
        #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    @Test("Returns false for non-existent file")
    func cleanNonexistentFile() {
        let result = Cleaner.clean(path: "/nonexistent/file", moveToTrash: false)
        #expect(!result)
    }

    // MARK: - cleanDirectory() Tests

    @Test("Cleans multiple AppleDouble files")
    func cleanDirectoryMultipleFiles() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        for i in 0 ..< 5 {
            _ = try fixture.createAppleDouble(name: "._file\(i)")
        }

        // Regular file should not be cleaned
        try Data("hello".utf8).write(to: fixture.tempDir.appendingPathComponent("regular.txt"))

        let cleaned = Cleaner.cleanDirectory(at: fixture.tempDir.path, moveToTrash: false)

        #expect(cleaned == 5)
        #expect(FileManager.default.fileExists(atPath: fixture.tempDir.appendingPathComponent("regular.txt").path))
    }

    @Test("Dry run doesn't delete files")
    func cleanDirectoryDryRun() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let file = try fixture.createAppleDouble(name: "._dryrunfile")

        let cleaned = Cleaner.cleanDirectory(at: fixture.tempDir.path, moveToTrash: false, dryRun: true)

        #expect(cleaned == 1)
        #expect(FileManager.default.fileExists(atPath: file.path))
    }

    @Test("Handles empty directory")
    func cleanDirectoryEmpty() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let emptyDir = fixture.tempDir.appendingPathComponent("empty")
        try FileManager.default.createDirectory(at: emptyDir, withIntermediateDirectories: true)

        let cleaned = Cleaner.cleanDirectory(at: emptyDir.path, moveToTrash: false)
        #expect(cleaned == 0)
    }

    // MARK: - Adversarial: Symlinks

    @Test("Cleans symlink without following")
    func cleanSymlink() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let realFile = try fixture.createAppleDouble(name: "._realfile")
        let symlink = fixture.tempDir.appendingPathComponent("._symlink")
        try FileManager.default.createSymbolicLink(at: symlink, withDestinationURL: realFile)

        let result = Cleaner.clean(path: symlink.path, moveToTrash: false)

        #expect(result)
        #expect(!FileManager.default.fileExists(atPath: symlink.path))
        #expect(FileManager.default.fileExists(atPath: realFile.path))
    }

    // MARK: - Adversarial: Special Filenames

    @Test("Handles Unicode filename")
    func cleanUnicodeFilename() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let file = try fixture.createAppleDouble(name: "._日本語ファイル")

        let result = Cleaner.clean(path: file.path, moveToTrash: false)

        #expect(result)
        #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    @Test("Handles filename with spaces")
    func cleanFilenameWithSpaces() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let file = try fixture.createAppleDouble(name: "._file with spaces")

        let result = Cleaner.clean(path: file.path, moveToTrash: false)

        #expect(result)
        #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    // MARK: - cleanMetadata() Tests

    @Test("Cleans .DS_Store files")
    func cleanMetadataDSStore() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let dsStore = fixture.tempDir.appendingPathComponent(".DS_Store")
        try Data("binary data".utf8).write(to: dsStore)

        let cleaned = Cleaner.cleanMetadata(at: fixture.tempDir.path, moveToTrash: false)

        #expect(cleaned >= 1)
        #expect(!FileManager.default.fileExists(atPath: dsStore.path))
    }
}
