import Foundation

/// Defines the cleaning behavior for a volume.
enum VolumeCleanBehavior: String, Codable, CaseIterable, Identifiable {
    case automatic // Clean on mount
    case ask // Show notification with option to clean
    case manual // Only when requested
    case ignore // Never clean

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .automatic:
            "Automatic"
        case .ask:
            "Ask First"
        case .manual:
            "Manual Only"
        case .ignore:
            "Ignore"
        }
    }

    var description: String {
        switch self {
        case .automatic:
            "Clean immediately when the volume is mounted"
        case .ask:
            "Show a notification asking whether to clean"
        case .manual:
            "Only clean when you explicitly request it"
        case .ignore:
            "Never clean this volume automatically"
        }
    }

    var systemImage: String {
        switch self {
        case .automatic:
            "bolt.fill"
        case .ask:
            "questionmark.circle"
        case .manual:
            "hand.tap"
        case .ignore:
            "nosign"
        }
    }
}

/// Stores settings for a specific volume.
struct VolumeSettings: Identifiable, Codable, Equatable {
    let id: UUID
    var volumeUUID: String
    var volumeName: String
    var behavior: VolumeCleanBehavior
    var lastCleaned: Date?
    var totalFilesCleaned: Int

    init(
        id: UUID = UUID(),
        volumeUUID: String,
        volumeName: String,
        behavior: VolumeCleanBehavior = .automatic,
        lastCleaned: Date? = nil,
        totalFilesCleaned: Int = 0
    ) {
        self.id = id
        self.volumeUUID = volumeUUID
        self.volumeName = volumeName
        self.behavior = behavior
        self.lastCleaned = lastCleaned
        self.totalFilesCleaned = totalFilesCleaned
    }
}

/// Manages per-volume settings storage.
final class VolumeSettingsStore: ObservableObject {
    @Published var volumeSettings: [VolumeSettings] = []

    private let storageKey = "volumeSettings"

    init() {
        load()
    }

    func load() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let settings = try? JSONDecoder().decode([VolumeSettings].self, from: data)
        else {
            volumeSettings = []
            return
        }
        volumeSettings = settings
    }

    func save() {
        guard let data = try? JSONEncoder().encode(volumeSettings) else { return }
        UserDefaults.standard.set(data, forKey: storageKey)
    }

    func settings(for volumeUUID: String) -> VolumeSettings? {
        volumeSettings.first { $0.volumeUUID == volumeUUID }
    }

    func behavior(for volumeUUID: String, volumeName _: String) -> VolumeCleanBehavior {
        if let existing = settings(for: volumeUUID) {
            return existing.behavior
        }
        // Default behavior for new volumes
        return .automatic
    }

    func updateSettings(for volumeUUID: String, volumeName: String, behavior: VolumeCleanBehavior) {
        if let index = volumeSettings.firstIndex(where: { $0.volumeUUID == volumeUUID }) {
            volumeSettings[index].behavior = behavior
            volumeSettings[index].volumeName = volumeName // Update name in case it changed
        } else {
            let newSettings = VolumeSettings(
                volumeUUID: volumeUUID,
                volumeName: volumeName,
                behavior: behavior
            )
            volumeSettings.append(newSettings)
        }
        save()
    }

    func recordCleaning(for volumeUUID: String, volumeName: String, filesCleaned: Int) {
        if let index = volumeSettings.firstIndex(where: { $0.volumeUUID == volumeUUID }) {
            volumeSettings[index].lastCleaned = Date()
            volumeSettings[index].totalFilesCleaned += filesCleaned
        } else {
            let newSettings = VolumeSettings(
                volumeUUID: volumeUUID,
                volumeName: volumeName,
                behavior: .automatic,
                lastCleaned: Date(),
                totalFilesCleaned: filesCleaned
            )
            volumeSettings.append(newSettings)
        }
        save()
    }
}
