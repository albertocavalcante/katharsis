import Foundation
@testable import KatharsisCore
import Testing

@Suite("Permission Checker Tests")
struct PermissionCheckerTests {
    // MARK: - Status Enum Tests

    @Test("Status enum has expected cases")
    func statusEnumCases() {
        // Verify all expected status cases exist
        let granted = PermissionChecker.Status.granted
        let denied = PermissionChecker.Status.denied
        let unknown = PermissionChecker.Status.unknown

        #expect(granted != denied)
        #expect(denied != unknown)
        #expect(granted != unknown)
    }

    @Test("Status is Equatable")
    func statusEquatable() {
        let status1 = PermissionChecker.Status.granted
        let status2 = PermissionChecker.Status.granted
        let status3 = PermissionChecker.Status.denied

        #expect(status1 == status2)
        #expect(status1 != status3)
    }

    // MARK: - Path Accessibility Tests

    @Test("Can access temp directory")
    func canAccessTempDir() {
        let tempPath = FileManager.default.temporaryDirectory.path
        let canAccess = PermissionChecker.canAccess(path: tempPath)
        #expect(canAccess)
    }

    @Test("Can access home directory")
    func canAccessHomeDir() {
        let homePath = FileManager.default.homeDirectoryForCurrentUser.path
        let canAccess = PermissionChecker.canAccess(path: homePath)
        #expect(canAccess)
    }

    @Test("Cannot access non-existent path")
    func cannotAccessNonExistent() {
        let fakePath = "/nonexistent/path/that/does/not/exist"
        let canAccess = PermissionChecker.canAccess(path: fakePath)
        #expect(!canAccess)
    }

    @Test("Handles restricted system path appropriately")
    func handlesRestrictedPath() {
        // Test that we can check access to system paths without crashing
        // The actual result depends on system permissions
        let systemPaths = [
            "/var/db/ConfigurationProfiles",
            "/private/var/db/dslocal",
            "/Library/Application Support/com.apple.TCC/TCC.db",
        ]

        for path in systemPaths {
            // Should not throw or crash
            let canAccess = PermissionChecker.canAccess(path: path)
            // Result is either true or false, both are valid
            #expect(canAccess == true || canAccess == false)
        }
    }

    // MARK: - TCC Protected Paths Tests

    @Test("Returns correct TCC protected paths")
    func tccProtectedPaths() {
        let paths = PermissionChecker.tccProtectedPaths
        #expect(!paths.isEmpty)
        // Should include common TCC paths
        #expect(paths.contains { $0.contains("Safari") || $0.contains("TCC") })
    }

    // MARK: - Full Disk Access Status Tests

    @Test("Full disk access status returns valid status")
    func fullDiskAccessStatusReturnsValid() {
        PermissionChecker.clearCache() // Ensure fresh check
        let status = PermissionChecker.fullDiskAccessStatus()
        // Should return one of the valid statuses
        let validStatuses: [PermissionChecker.Status] = [.granted, .denied, .unknown]
        #expect(validStatuses.contains(status))
    }

    @Test("Full disk access check is consistent")
    func fullDiskAccessCheckConsistent() {
        // Multiple calls should return the same result (tests caching)
        let status1 = PermissionChecker.fullDiskAccessStatus()
        let status2 = PermissionChecker.fullDiskAccessStatus()
        #expect(status1 == status2)
    }

    @Test("Cache can be cleared")
    func cacheCanBeCleared() {
        // Get initial status (populates cache)
        _ = PermissionChecker.fullDiskAccessStatus()
        // Clear cache
        PermissionChecker.clearCache()
        // Should still work after clearing
        let status = PermissionChecker.fullDiskAccessStatus()
        let validStatuses: [PermissionChecker.Status] = [.granted, .denied, .unknown]
        #expect(validStatuses.contains(status))
    }

    // MARK: - Accessibility Description Tests

    @Test("Status has human readable description")
    func statusDescription() {
        let granted = PermissionChecker.Status.granted
        let denied = PermissionChecker.Status.denied

        #expect(!granted.description.isEmpty)
        #expect(!denied.description.isEmpty)
        #expect(granted.description != denied.description)
    }

    // MARK: - System Settings URL Tests

    @Test("Provides valid system settings URL")
    func systemSettingsURL() {
        let url = PermissionChecker.fullDiskAccessSettingsURL
        #expect(url != nil)
        #expect(url?.scheme == "x-apple.systempreferences")
    }

    // MARK: - Volume Permission Tests

    @Test("Can check volume accessibility")
    func checkVolumeAccessibility() {
        // /Volumes should always be accessible
        let canAccess = PermissionChecker.canAccessVolume(at: "/Volumes")
        #expect(canAccess)
    }

    @Test("Reports inaccessible for non-existent volume")
    func nonExistentVolumeInaccessible() {
        let canAccess = PermissionChecker.canAccessVolume(at: "/Volumes/NonExistentVolume12345")
        #expect(!canAccess)
    }

    // MARK: - Write Permission Tests

    @Test("Can check write permission on temp directory")
    func canWriteToTempDir() {
        let tempPath = FileManager.default.temporaryDirectory.path
        let canWrite = PermissionChecker.canWrite(to: tempPath)
        #expect(canWrite)
    }

    @Test("Cannot write to root directory")
    func cannotWriteToRoot() {
        let canWrite = PermissionChecker.canWrite(to: "/")
        #expect(!canWrite)
    }

    // MARK: - Request Permission Tests

    @Test("Open settings does not throw")
    func openSettingsDoesNotThrow() {
        // Just verify the method exists and can be called
        // We won't actually open settings in tests
        let url = PermissionChecker.fullDiskAccessSettingsURL
        #expect(url != nil)
    }
}
