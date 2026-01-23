import CoreServices
import Foundation

public class FSEventsMonitor {
    private let path: String
    private let callback: (String) -> Void
    private var stream: FSEventStreamRef?

    public init(path: String, callback: @escaping (String) -> Void) {
        self.path = path
        self.callback = callback
    }

    public func start() {
        let pathsToWatch = [path] as CFArray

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

                for i in 0 ..< numEvents {
                    let path = paths[i]
                    let flags = eventFlags[i]

                    // Only process file creation events
                    let isCreated = (flags & UInt32(kFSEventStreamEventFlagItemCreated)) != 0
                    let isFile = (flags & UInt32(kFSEventStreamEventFlagItemIsFile)) != 0

                    if isCreated, isFile {
                        monitor.callback(path)
                    }
                }
            },
            &context,
            pathsToWatch,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            0.5, // Latency in seconds
            flags
        ) else {
            print("[Katharsis] Failed to create FSEventStream for \(path)")
            return
        }

        self.stream = stream
        FSEventStreamSetDispatchQueue(stream, DispatchQueue.global(qos: .utility))
        FSEventStreamStart(stream)

        print("[Katharsis] Started monitoring: \(path)")
    }

    public func stop() {
        guard let stream else { return }

        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
        self.stream = nil

        print("[Katharsis] Stopped monitoring: \(path)")
    }

    deinit {
        stop()
    }
}
