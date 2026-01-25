import CoreServices
import Foundation
import os

/// Configuration for FSEventsMonitor with preset configurations for different use cases.
public struct FSEventsMonitorConfiguration: Sendable {
    /// Latency passed to FSEvents (how long FSEvents waits before delivering events)
    public let fsEventsLatency: TimeInterval

    /// Window for coalescing multiple events into a single callback
    public let coalescingWindow: TimeInterval

    public init(fsEventsLatency: TimeInterval, coalescingWindow: TimeInterval) {
        self.fsEventsLatency = fsEventsLatency
        self.coalescingWindow = coalescingWindow
    }

    /// Default configuration for general file monitoring (0.5s latency, 150ms coalescing)
    public static let `default` = FSEventsMonitorConfiguration(
        fsEventsLatency: 0.5,
        coalescingWindow: 0.15
    )

    /// Low-latency configuration for git pack directories (0.1s latency, 50ms coalescing)
    public static let gitPackDirectory = FSEventsMonitorConfiguration(
        fsEventsLatency: 0.1,
        coalescingWindow: 0.05
    )

    /// Background monitoring configuration (1.0s latency, 500ms coalescing)
    public static let background = FSEventsMonitorConfiguration(
        fsEventsLatency: 1.0,
        coalescingWindow: 0.5
    )
}

public class FSEventsMonitor: @unchecked Sendable {
    private let path: String
    private let configuration: FSEventsMonitorConfiguration
    private let callback: @Sendable ([String]) -> Void
    private var stream: FSEventStreamRef?

    /// Queue for coalescing events
    private let coalescingQueue: DispatchQueue

    /// Key for identifying the coalescing queue (used to prevent deadlock in stop())
    private static let coalescingQueueKey = DispatchSpecificKey<Bool>()

    /// Accumulated events during coalescing window
    private var pendingEvents: Set<String> = []

    /// Work item for delivering coalesced events
    private var coalescingWorkItem: DispatchWorkItem?

    public init(
        path: String,
        configuration: FSEventsMonitorConfiguration = .default,
        callback: @escaping @Sendable ([String]) -> Void
    ) {
        self.path = path
        self.configuration = configuration
        self.callback = callback

        // Create queue and set specific key for deadlock prevention in stop()
        let queue = DispatchQueue(label: "com.katharsis.fsevents.coalescing")
        queue.setSpecific(key: Self.coalescingQueueKey, value: true)
        coalescingQueue = queue
    }

    public func start() {
        let monitoredPath = path
        let pathsToWatch = [monitoredPath] as CFArray

        var context = FSEventStreamContext(
            version: 0,
            info: Unmanaged.passUnretained(self).toOpaque(),
            retain: nil,
            release: nil,
            copyDescription: nil
        )

        let flags = UInt32(
            kFSEventStreamCreateFlagUseCFTypes |
                kFSEventStreamCreateFlagFileEvents |
                kFSEventStreamCreateFlagNoDefer
        )

        guard let stream = FSEventStreamCreate(
            kCFAllocatorDefault,
            { _, info, numEvents, eventPaths, eventFlags, _ in
                guard let info else { return }
                let monitor = Unmanaged<FSEventsMonitor>.fromOpaque(info).takeUnretainedValue()

                guard let paths = unsafeBitCast(eventPaths, to: NSArray.self) as? [String] else {
                    return
                }

                var createdFiles: [String] = []
                for i in 0 ..< numEvents {
                    let path = paths[i]
                    let flags = eventFlags[i]

                    // Only process file creation events
                    let isCreated = (flags & UInt32(kFSEventStreamEventFlagItemCreated)) != 0
                    let isFile = (flags & UInt32(kFSEventStreamEventFlagItemIsFile)) != 0

                    if isCreated, isFile {
                        createdFiles.append(path)
                    }
                }

                if !createdFiles.isEmpty {
                    monitor.scheduleCoalescedDelivery(paths: createdFiles)
                }
            },
            &context,
            pathsToWatch,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            configuration.fsEventsLatency,
            flags
        ) else {
            Log.monitor.error("Failed to create FSEventStream for \(monitoredPath)")
            return
        }

        self.stream = stream
        FSEventStreamSetDispatchQueue(stream, DispatchQueue.global(qos: .utility))
        FSEventStreamStart(stream)

        Log.monitor.info("Started monitoring: \(monitoredPath)")
    }

    /// Schedules coalesced delivery of events within the coalescing window.
    private func scheduleCoalescedDelivery(paths: [String]) {
        coalescingQueue.async { [weak self] in
            guard let self else { return }

            // Add new paths to pending set (deduplicates automatically)
            for path in paths {
                pendingEvents.insert(path)
            }

            // Cancel existing delivery if any
            coalescingWorkItem?.cancel()

            // Schedule new delivery after coalescing window
            let workItem = DispatchWorkItem { [weak self] in
                self?.deliverCoalescedEvents()
            }
            coalescingWorkItem = workItem

            coalescingQueue.asyncAfter(
                deadline: .now() + configuration.coalescingWindow,
                execute: workItem
            )
        }
    }

    /// Delivers accumulated events to callback.
    /// Note: This method is always called on coalescingQueue via asyncAfter.
    private func deliverCoalescedEvents() {
        // Already on coalescingQueue - no need for additional async dispatch
        guard !pendingEvents.isEmpty else { return }

        let events = Array(pendingEvents)
        pendingEvents.removeAll()
        coalescingWorkItem = nil

        // Deliver on main queue for UI safety
        DispatchQueue.main.async { [weak self] in
            self?.callback(events)
        }
    }

    public func stop() {
        guard let stream else { return }

        let monitoredPath = path
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
        self.stream = nil

        // Cancel any pending coalesced delivery (synchronized with coalescingQueue)
        // Check if we're already on the queue to prevent deadlock (e.g., if deinit is called from a callback)
        let cleanup = { [self] in
            coalescingWorkItem?.cancel()
            coalescingWorkItem = nil
            pendingEvents.removeAll()
        }

        if DispatchQueue.getSpecific(key: Self.coalescingQueueKey) == true {
            // Already on coalescingQueue - execute directly to avoid deadlock
            cleanup()
        } else {
            // Not on coalescingQueue - use sync to ensure cleanup completes before returning
            coalescingQueue.sync(execute: cleanup)
        }

        Log.monitor.info("Stopped monitoring: \(monitoredPath)")
    }

    deinit {
        stop()
    }
}
