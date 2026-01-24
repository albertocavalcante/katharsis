import Foundation

/// Represents a single file that was deleted during cleaning.
struct DeletedFile: Identifiable, Codable, Equatable {
    let id: UUID
    let originalPath: String
    let trashPath: String?
    let fileType: MetadataType
    let sizeBytes: Int64
    let fileName: String

    init(
        id: UUID = UUID(),
        originalPath: String,
        trashPath: String? = nil,
        fileType: MetadataType,
        sizeBytes: Int64
    ) {
        self.id = id
        self.originalPath = originalPath
        self.trashPath = trashPath
        self.fileType = fileType
        self.sizeBytes = sizeBytes
        fileName = URL(fileURLWithPath: originalPath).lastPathComponent
    }

    /// Whether this file can be restored from Trash.
    var canUndo: Bool {
        guard let trashPath else { return false }
        return FileManager.default.fileExists(atPath: trashPath)
    }
}

/// Represents a cleaning event (one or more files cleaned at once).
struct CleaningEvent: Identifiable, Codable, Equatable {
    let id: UUID
    let timestamp: Date
    let volumeName: String
    let volumePath: String
    var filesDeleted: [DeletedFile]
    let wasAutomatic: Bool

    init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        volumeName: String,
        volumePath: String,
        filesDeleted: [DeletedFile],
        wasAutomatic: Bool
    ) {
        self.id = id
        self.timestamp = timestamp
        self.volumeName = volumeName
        self.volumePath = volumePath
        self.filesDeleted = filesDeleted
        self.wasAutomatic = wasAutomatic
    }

    /// Total size of all deleted files.
    var totalSizeBytes: Int64 {
        filesDeleted.reduce(0) { $0 + $1.sizeBytes }
    }

    /// Number of files that can still be restored.
    var undoableCount: Int {
        filesDeleted.filter(\.canUndo).count
    }

    /// Human-readable description of the event.
    var summary: String {
        let count = filesDeleted.count
        let sizeStr = ByteCountFormatter.string(fromByteCount: totalSizeBytes, countStyle: .file)
        return "\(count) file\(count == 1 ? "" : "s") (\(sizeStr))"
    }
}

/// Manages the activity log for cleaning events.
final class ActivityLogStore: ObservableObject {
    @Published var events: [CleaningEvent] = []

    private let storageKey = "activityLog"
    private let maxEvents = 1000 // Limit stored events

    static let shared = ActivityLogStore()

    private init() {
        load()
    }

    func load() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let events = try? JSONDecoder().decode([CleaningEvent].self, from: data)
        else {
            self.events = []
            return
        }
        self.events = events
    }

    func save() {
        // Trim to max events
        let eventsToSave = Array(events.prefix(maxEvents))
        guard let data = try? JSONEncoder().encode(eventsToSave) else { return }
        UserDefaults.standard.set(data, forKey: storageKey)
    }

    func logEvent(_ event: CleaningEvent) {
        events.insert(event, at: 0)
        save()
    }

    func undoEvent(_ event: CleaningEvent) -> Int {
        var restoredCount = 0

        for file in event.filesDeleted where file.canUndo {
            if let trashPath = file.trashPath {
                do {
                    try FileManager.default.moveItem(
                        atPath: trashPath,
                        toPath: file.originalPath
                    )
                    restoredCount += 1
                } catch {
                    print("[Katharsis] Failed to restore \(file.fileName): \(error.localizedDescription)")
                }
            }
        }

        // Update the event to reflect restored files
        if let index = events.firstIndex(where: { $0.id == event.id }) {
            events[index].filesDeleted = events[index].filesDeleted.filter { !$0.canUndo }
            if events[index].filesDeleted.isEmpty {
                events.remove(at: index)
            }
            save()
        }

        return restoredCount
    }

    func clearAllEvents() {
        events.removeAll()
        save()
    }

    /// Total space saved across all events.
    var totalSpaceSaved: Int64 {
        events.reduce(0) { $0 + $1.totalSizeBytes }
    }

    /// Total files cleaned across all events.
    var totalFilesCleaned: Int {
        events.reduce(0) { $0 + $1.filesDeleted.count }
    }

    /// Events from the last 24 hours.
    var recentEvents: [CleaningEvent] {
        let cutoff = Date().addingTimeInterval(-24 * 60 * 60)
        return events.filter { $0.timestamp > cutoff }
    }

    /// Events grouped by volume name.
    var eventsByVolume: [String: [CleaningEvent]] {
        Dictionary(grouping: events, by: \.volumeName)
    }
}
