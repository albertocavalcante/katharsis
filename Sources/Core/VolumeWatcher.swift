import DiskArbitration
import Foundation

public struct MountedVolume {
    public let name: String
    public let path: String
    public let fileSystem: String

    public init(name: String, path: String, fileSystem: String) {
        self.name = name
        self.path = path
        self.fileSystem = fileSystem
    }

    public var isExFATOrFAT32: Bool {
        let fs = fileSystem.lowercased()
        return fs.contains("exfat") || fs.contains("fat32") || fs.contains("msdos")
    }
}

public class VolumeWatcher {
    private var session: DASession?
    private let onMount: (MountedVolume) -> Void
    private let onUnmount: (MountedVolume) -> Void

    public init(onMount: @escaping (MountedVolume) -> Void, onUnmount: @escaping (MountedVolume) -> Void) {
        self.onMount = onMount
        self.onUnmount = onUnmount
    }

    public func startWatching() {
        guard let session = DASessionCreate(kCFAllocatorDefault) else {
            print("[Katharsis] Failed to create DiskArbitration session")
            return
        }
        self.session = session

        DASessionSetDispatchQueue(session, DispatchQueue.global(qos: .utility))

        // Watch for disk mounts
        DARegisterDiskAppearedCallback(
            session,
            nil,
            { disk, context in
                guard let context else { return }
                let watcher = Unmanaged<VolumeWatcher>.fromOpaque(context).takeUnretainedValue()
                watcher.handleDiskAppeared(disk)
            },
            Unmanaged.passUnretained(self).toOpaque()
        )

        // Watch for disk unmounts
        DARegisterDiskDisappearedCallback(
            session,
            nil,
            { disk, context in
                guard let context else { return }
                let watcher = Unmanaged<VolumeWatcher>.fromOpaque(context).takeUnretainedValue()
                watcher.handleDiskDisappeared(disk)
            },
            Unmanaged.passUnretained(self).toOpaque()
        )

        // Scan already-mounted volumes
        scanMountedVolumes()
    }

    public func stopWatching() {
        if let session {
            DASessionSetDispatchQueue(session, nil)
        }
        session = nil
    }

    private func handleDiskAppeared(_ disk: DADisk) {
        guard let volume = volumeInfo(from: disk) else { return }
        DispatchQueue.main.async {
            self.onMount(volume)
        }
    }

    private func handleDiskDisappeared(_ disk: DADisk) {
        guard let volume = volumeInfo(from: disk) else { return }
        DispatchQueue.main.async {
            self.onUnmount(volume)
        }
    }

    private func volumeInfo(from disk: DADisk) -> MountedVolume? {
        guard let description = DADiskCopyDescription(disk) as? [String: Any] else {
            return nil
        }

        guard let volumePath = description[kDADiskDescriptionVolumePathKey as String] as? URL else {
            return nil
        }

        let name = description[kDADiskDescriptionVolumeNameKey as String] as? String ?? "Unknown"
        let fileSystem = description[kDADiskDescriptionVolumeKindKey as String] as? String ?? ""

        return MountedVolume(
            name: name,
            path: volumePath.path,
            fileSystem: fileSystem
        )
    }

    private func scanMountedVolumes() {
        let volumesPath = "/Volumes"
        let fileManager = FileManager.default

        guard let volumes = try? fileManager.contentsOfDirectory(atPath: volumesPath) else {
            return
        }

        for volumeName in volumes {
            let volumePath = "\(volumesPath)/\(volumeName)"
            var isDirectory: ObjCBool = false

            guard fileManager.fileExists(atPath: volumePath, isDirectory: &isDirectory),
                  isDirectory.boolValue
            else {
                continue
            }

            // Get filesystem type using statfs
            let fileSystemType = getFileSystemType(forPath: volumePath)
            let volume = MountedVolume(
                name: volumeName,
                path: volumePath,
                fileSystem: fileSystemType
            )
            if volume.isExFATOrFAT32 {
                onMount(volume)
            }
        }
    }

    private func getFileSystemType(forPath path: String) -> String {
        var statInfo = statfs()
        guard statfs(path, &statInfo) == 0 else {
            return ""
        }
        let fsTypeName = withUnsafePointer(to: &statInfo.f_fstypename) {
            $0.withMemoryRebound(to: CChar.self, capacity: Int(MFSTYPENAMELEN)) {
                String(cString: $0)
            }
        }
        return fsTypeName
    }
}
