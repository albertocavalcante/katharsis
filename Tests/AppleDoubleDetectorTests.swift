import Foundation
@testable import KatharsisCore
import Testing

@Suite("AppleDouble Detector Tests")
struct AppleDoubleDetectorTests {
    // MARK: - Test Fixtures

    struct TestFixture {
        let tempDir: URL

        init() throws {
            tempDir = FileManager.default.temporaryDirectory
                .appendingPathComponent("katharsis-test-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        }

        func cleanup() {
            try? FileManager.default.removeItem(at: tempDir)
        }

        func createAppleDouble(name: String) throws -> URL {
            let filePath = tempDir.appendingPathComponent(name)
            var data = Data()
            data.append(contentsOf: [0x00, 0x05, 0x16, 0x07]) // Magic
            data.append(contentsOf: [0x00, 0x02, 0x00, 0x00]) // Version
            data.append(contentsOf: Array(repeating: UInt8(0), count: 16))
            try data.write(to: filePath)
            return filePath
        }
    }

    // MARK: - Valid AppleDouble Detection

    @Test("Detects valid AppleDouble file")
    func validAppleDoubleFile() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let filePath = try fixture.createAppleDouble(name: "._testfile")
        #expect(AppleDoubleDetector.isAppleDouble(at: filePath.path))
    }

    @Test("Detects AppleDouble with extended content")
    func validAppleDoubleWithExtendedContent() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let filePath = fixture.tempDir.appendingPathComponent("._document.pdf")
        var data = Data()
        data.append(contentsOf: [0x00, 0x05, 0x16, 0x07])
        data.append(contentsOf: [0x00, 0x02, 0x00, 0x00])
        data.append(contentsOf: Array(repeating: UInt8(0xAB), count: 1024))
        try data.write(to: filePath)

        #expect(AppleDoubleDetector.isAppleDouble(at: filePath.path))
    }

    // MARK: - Invalid Files

    @Test("Rejects file without AppleDouble prefix")
    func fileWithoutAppleDoublePrefix() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let filePath = fixture.tempDir.appendingPathComponent("regularfile.txt")
        try Data([0x00, 0x05, 0x16, 0x07]).write(to: filePath)

        #expect(!AppleDoubleDetector.isAppleDouble(at: filePath.path))
    }

    @Test("Rejects file with prefix but wrong magic")
    func fileWithPrefixButWrongMagic() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let filePath = fixture.tempDir.appendingPathComponent("._fakefile")
        try Data([0xDE, 0xAD, 0xBE, 0xEF]).write(to: filePath)

        #expect(!AppleDoubleDetector.isAppleDouble(at: filePath.path))
    }

    @Test("Rejects non-existent file")
    func nonExistentFile() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let filePath = fixture.tempDir.appendingPathComponent("._nonexistent")
        #expect(!AppleDoubleDetector.isAppleDouble(at: filePath.path))
    }

    // MARK: - Adversarial: Truncated/Corrupted Files

    @Test("Rejects empty file")
    func emptyFile() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let filePath = fixture.tempDir.appendingPathComponent("._empty")
        try Data().write(to: filePath)

        #expect(!AppleDoubleDetector.isAppleDouble(at: filePath.path))
    }

    @Test("Rejects truncated file (1 byte)")
    func truncatedFileOneByte() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let filePath = fixture.tempDir.appendingPathComponent("._truncated1")
        try Data([0x00]).write(to: filePath)

        #expect(!AppleDoubleDetector.isAppleDouble(at: filePath.path))
    }

    @Test("Rejects truncated file (3 bytes)")
    func truncatedFileThreeBytes() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let filePath = fixture.tempDir.appendingPathComponent("._truncated3")
        try Data([0x00, 0x05, 0x16]).write(to: filePath)

        #expect(!AppleDoubleDetector.isAppleDouble(at: filePath.path))
    }

    @Test("Accepts exactly 4 bytes valid magic")
    func exactlyFourBytesValidMagic() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let filePath = fixture.tempDir.appendingPathComponent("._minimal")
        try Data([0x00, 0x05, 0x16, 0x07]).write(to: filePath)

        #expect(AppleDoubleDetector.isAppleDouble(at: filePath.path))
    }

    // MARK: - Adversarial: Unicode and Special Filenames

    @Test("Handles Unicode filename")
    func unicodeFilename() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let filePath = try fixture.createAppleDouble(name: "._日本語ファイル")
        #expect(AppleDoubleDetector.isAppleDouble(at: filePath.path))
    }

    @Test("Handles emoji filename")
    func emojiFilename() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let filePath = try fixture.createAppleDouble(name: "._🔥💯")
        #expect(AppleDoubleDetector.isAppleDouble(at: filePath.path))
    }

    @Test("Handles filename with spaces")
    func filenameWithSpaces() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let filePath = try fixture.createAppleDouble(name: "._file with spaces.txt")
        #expect(AppleDoubleDetector.isAppleDouble(at: filePath.path))
    }

    // MARK: - Adversarial: Path Traversal

    @Test("Handles path traversal attempt gracefully")
    func pathTraversalAttempt() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let maliciousPath = fixture.tempDir.path + "/._../../../etc/passwd"
        #expect(!AppleDoubleDetector.isAppleDouble(at: maliciousPath))
    }

    // MARK: - Adversarial: Symlinks

    @Test("Follows symlink to valid AppleDouble")
    func symlinkToValidAppleDouble() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let realFile = try fixture.createAppleDouble(name: "._realfile")
        let symlink = fixture.tempDir.appendingPathComponent("._symlink")
        try FileManager.default.createSymbolicLink(at: symlink, withDestinationURL: realFile)

        #expect(AppleDoubleDetector.isAppleDouble(at: symlink.path))
    }

    @Test("Handles broken symlink gracefully")
    func brokenSymlink() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let symlink = fixture.tempDir.appendingPathComponent("._brokensymlink")
        let nonexistent = fixture.tempDir.appendingPathComponent("._doesnotexist")
        try FileManager.default.createSymbolicLink(at: symlink, withDestinationURL: nonexistent)

        #expect(!AppleDoubleDetector.isAppleDouble(at: symlink.path))
    }

    // MARK: - Adversarial: Directories

    @Test("Rejects directory with AppleDouble prefix")
    func directoryWithAppleDoublePrefix() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let dirPath = fixture.tempDir.appendingPathComponent("._directory")
        try FileManager.default.createDirectory(at: dirPath, withIntermediateDirectories: true)

        #expect(!AppleDoubleDetector.isAppleDouble(at: dirPath.path))
    }

    // MARK: - Adversarial: Magic Byte Variations

    @Test("Rejects AppleSingle magic")
    func appleSingleMagic() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let filePath = fixture.tempDir.appendingPathComponent("._applesingle")
        try Data([0x00, 0x05, 0x16, 0x00]).write(to: filePath)

        #expect(!AppleDoubleDetector.isAppleDouble(at: filePath.path))
    }

    @Test("Rejects almost-valid magic")
    func almostAppleDoubleMagic() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let filePath = fixture.tempDir.appendingPathComponent("._almostvalid")
        try Data([0x00, 0x05, 0x16, 0x06]).write(to: filePath)

        #expect(!AppleDoubleDetector.isAppleDouble(at: filePath.path))
    }

    @Test("Rejects little-endian magic")
    func littleEndianMagic() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let filePath = fixture.tempDir.appendingPathComponent("._wrongendian")
        try Data([0x07, 0x16, 0x05, 0x00]).write(to: filePath)

        #expect(!AppleDoubleDetector.isAppleDouble(at: filePath.path))
    }

    // MARK: - Directory Scanning

    @Test("Finds AppleDouble files in mixed directory")
    func findAppleDoubleFilesMixedDirectory() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let valid1 = try fixture.createAppleDouble(name: "._valid1")
        let valid2 = try fixture.createAppleDouble(name: "._valid2")

        // Invalid file
        let invalid = fixture.tempDir.appendingPathComponent("._invalid")
        try Data([0xDE, 0xAD, 0xBE, 0xEF]).write(to: invalid)

        // Regular file
        let regular = fixture.tempDir.appendingPathComponent("regularfile.txt")
        try Data("Hello World".utf8).write(to: regular)

        let found = AppleDoubleDetector.findAppleDoubleFiles(in: fixture.tempDir.path)

        #expect(found.count == 2)
        #expect(found.contains(valid1.path))
        #expect(found.contains(valid2.path))
    }

    @Test("Returns empty for empty directory")
    func findAppleDoubleFilesEmptyDirectory() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let emptyDir = fixture.tempDir.appendingPathComponent("empty")
        try FileManager.default.createDirectory(at: emptyDir, withIntermediateDirectories: true)

        let found = AppleDoubleDetector.findAppleDoubleFiles(in: emptyDir.path)
        #expect(found.isEmpty)
    }

    @Test("Returns empty for non-existent directory")
    func findAppleDoubleFilesNonexistentDirectory() {
        let found = AppleDoubleDetector.findAppleDoubleFiles(in: "/nonexistent/path")
        #expect(found.isEmpty)
    }

    @Test("Finds files in nested directories")
    func findAppleDoubleFilesNestedDirectories() throws {
        let fixture = try TestFixture()
        defer { fixture.cleanup() }

        let subdir = fixture.tempDir.appendingPathComponent("subdir")
        let deepdir = subdir.appendingPathComponent("deep")
        try FileManager.default.createDirectory(at: deepdir, withIntermediateDirectories: true)

        _ = try fixture.createAppleDouble(name: "._root")

        let subFile = subdir.appendingPathComponent("._sub")
        try Data([0x00, 0x05, 0x16, 0x07]).write(to: subFile)

        let deepFile = deepdir.appendingPathComponent("._deep")
        try Data([0x00, 0x05, 0x16, 0x07]).write(to: deepFile)

        let found = AppleDoubleDetector.findAppleDoubleFiles(in: fixture.tempDir.path)
        #expect(found.count == 3)
    }
}
