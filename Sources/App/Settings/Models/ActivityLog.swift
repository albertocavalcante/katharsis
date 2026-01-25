import AppKit
import Foundation
import KatharsisCore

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
@MainActor
final class ActivityLogStore: ObservableObject {
    @Published var events: [CleaningEvent] = []

    private let storageKey = "activityLog"
    private let maxEvents = 1000 // Limit stored events

    /// Debounce interval for batching saves
    private let saveDebounceInterval: TimeInterval = 2.0

    /// Serial queue for save operations
    private let saveQueue = DispatchQueue(label: "com.katharsis.activitylog.save")

    /// Pending save work item (for debouncing)
    private var saveWorkItem: DispatchWorkItem?

    static let shared = ActivityLogStore()

    private init() {
        load()
        setupTerminationHandler()
    }

    /// Registers for app termination to flush pending saves
    private func setupTerminationHandler() {
        NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.flushPendingSave()
            }
        }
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

    /// Schedules a debounced save operation.
    /// Multiple calls within the debounce window will be coalesced into a single save.
    /// - Important: Must be called from the main thread.
    func save() {
        dispatchPrecondition(condition: .onQueue(.main))
        scheduleDebouncedSave()
    }

    /// Internal: schedules a debounced save
    /// - Precondition: Must be called from the main thread (accesses @Published events)
    private func scheduleDebouncedSave() {
        saveWorkItem?.cancel()

        // Capture events snapshot on main thread to avoid data race
        // This method must be called from main thread since events is @Published
        let eventsSnapshot = Array(events.prefix(maxEvents))

        let workItem = DispatchWorkItem { [weak self] in
            self?.performSave(events: eventsSnapshot)
        }
        saveWorkItem = workItem

        saveQueue.asyncAfter(deadline: .now() + saveDebounceInterval, execute: workItem)
    }

    /// Internal: performs the actual save to UserDefaults
    private func performSave(events: [CleaningEvent]) {
        guard let data = try? JSONEncoder().encode(events) else { return }
        UserDefaults.standard.set(data, forKey: storageKey)
    }

    /// Immediately flushes any pending save operation.
    /// Call this before app termination or when immediate persistence is required.
    /// - Important: Must be called from the main thread.
    func flushPendingSave() {
        dispatchPrecondition(condition: .onQueue(.main))
        saveWorkItem?.cancel()
        saveWorkItem = nil
        // Capture and save synchronously on current thread (main thread)
        let eventsSnapshot = Array(events.prefix(maxEvents))
        performSave(events: eventsSnapshot)
    }

    /// Logs a cleaning event to the activity log.
    /// - Important: Must be called from the main thread.
    func logEvent(_ event: CleaningEvent) {
        dispatchPrecondition(condition: .onQueue(.main))
        events.insert(event, at: 0)
        save()
    }

    /// Attempts to restore files from a cleaning event.
    /// - Returns: Number of files successfully restored.
    /// - Important: Must be called from the main thread.
    func undoEvent(_ event: CleaningEvent) -> Int {
        dispatchPrecondition(condition: .onQueue(.main))
        var restoredCount = 0
        var restoredFileIds: Set<UUID> = []

        for file in event.filesDeleted where file.canUndo {
            if let trashPath = file.trashPath {
                do {
                    try FileManager.default.moveItem(
                        atPath: trashPath,
                        toPath: file.originalPath
                    )
                    restoredCount += 1
                    restoredFileIds.insert(file.id)
                } catch {
                    Log.app.error("Failed to restore \(file.fileName): \(error.localizedDescription)")
                }
            }
        }

        // Update the event to remove restored files (keep files that weren't restored)
        if let index = events.firstIndex(where: { $0.id == event.id }) {
            events[index].filesDeleted = events[index].filesDeleted.filter { !restoredFileIds.contains($0.id) }
            if events[index].filesDeleted.isEmpty {
                events.remove(at: index)
            }
            save()
        }

        return restoredCount
    }

    /// Removes all events from the activity log.
    /// - Important: Must be called from the main thread.
    func clearAllEvents() {
        dispatchPrecondition(condition: .onQueue(.main))
        events.removeAll()
        // Immediate save for destructive operations
        flushPendingSave()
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
