import Foundation
import SwiftUI

/// Centralized settings store for Katharsis preferences.
final class SettingsStore: ObservableObject {
    // MARK: - General Settings

    @AppStorage("launchAtLogin") var launchAtLogin = false
    @AppStorage("cleanOnMount") var cleanOnMount = true
    @AppStorage("showNotifications") var showNotifications = true
    @AppStorage("moveToTrash") var moveToTrash = true

    // MARK: - Metadata Type Settings

    @AppStorage("cleanAppleDouble") var cleanAppleDouble = true
    @AppStorage("cleanDsStore") var cleanDsStore = true
    @AppStorage("cleanSpotlight") var cleanSpotlight = false // Off by default - more invasive
    @AppStorage("cleanTrashes") var cleanTrashes = false // Off by default - user data
    @AppStorage("cleanFsEvents") var cleanFsEvents = false // Off by default - more invasive
    @AppStorage("cleanTemporaryItems") var cleanTemporaryItems = true

    // MARK: - Advanced Settings

    @AppStorage("confirmBeforeCleaning") var confirmBeforeCleaning = false
    @AppStorage("logDetailedActivity") var logDetailedActivity = true
    @AppStorage("watchNetworkVolumes") var watchNetworkVolumes = false

    // MARK: - Excluded Paths

    @Published var excludedPaths: [String] = []

    private let excludedPathsKey = "excludedPaths"

    // MARK: - Initialization

    init() {
        loadExcludedPaths()
    }

    // MARK: - Excluded Paths Management

    func loadExcludedPaths() {
        excludedPaths = UserDefaults.standard.stringArray(forKey: excludedPathsKey) ?? []
    }

    func saveExcludedPaths() {
        UserDefaults.standard.set(excludedPaths, forKey: excludedPathsKey)
    }

    func addExcludedPath(_ path: String) {
        guard !excludedPaths.contains(path) else { return }
        excludedPaths.append(path)
        saveExcludedPaths()
    }

    func removeExcludedPath(_ path: String) {
        excludedPaths.removeAll { $0 == path }
        saveExcludedPaths()
    }

    func isPathExcluded(_ path: String) -> Bool {
        excludedPaths.contains { path.hasPrefix($0) }
    }

    // MARK: - Metadata Type Helpers

    func isMetadataTypeEnabled(_ type: MetadataType) -> Bool {
        switch type {
        case .appleDouble:
            cleanAppleDouble
        case .dsStore:
            cleanDsStore
        case .spotlight:
            cleanSpotlight
        case .trashes:
            cleanTrashes
        case .fsEvents:
            cleanFsEvents
        case .temporaryItems:
            cleanTemporaryItems
        }
    }

    func setMetadataTypeEnabled(_ type: MetadataType, enabled: Bool) {
        switch type {
        case .appleDouble:
            cleanAppleDouble = enabled
        case .dsStore:
            cleanDsStore = enabled
        case .spotlight:
            cleanSpotlight = enabled
        case .trashes:
            cleanTrashes = enabled
        case .fsEvents:
            cleanFsEvents = enabled
        case .temporaryItems:
            cleanTemporaryItems = enabled
        }
    }

    /// Returns the list of enabled metadata types.
    var enabledMetadataTypes: [MetadataType] {
        MetadataType.allCases.filter { isMetadataTypeEnabled($0) }
    }
}
