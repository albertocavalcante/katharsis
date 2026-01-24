import Foundation

/// Represents different types of macOS metadata files that can be cleaned.
enum MetadataType: String, CaseIterable, Identifiable, Codable {
    case appleDouble
    case dsStore
    case spotlight
    case trashes
    case fsEvents
    case temporaryItems

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .appleDouble:
            "AppleDouble (._*)"
        case .dsStore:
            ".DS_Store"
        case .spotlight:
            "Spotlight Index"
        case .trashes:
            "Trash Folder"
        case .fsEvents:
            "FSEvents Log"
        case .temporaryItems:
            "Temporary Items"
        }
    }

    var systemImage: String {
        switch self {
        case .appleDouble:
            "doc.on.doc"
        case .dsStore:
            "folder.badge.gearshape"
        case .spotlight:
            "magnifyingglass"
        case .trashes:
            "trash"
        case .fsEvents:
            "clock.arrow.circlepath"
        case .temporaryItems:
            "clock"
        }
    }

    var description: String {
        switch self {
        case .appleDouble:
            "Hidden files starting with ._ that store extended attributes and resource forks. Safe to remove from non-Mac volumes."
        case .dsStore:
            "Desktop Services Store files that cache folder view settings. Safe to remove, will be recreated when needed."
        case .spotlight:
            "Spotlight search index (.Spotlight-V100). Safe to remove from external volumes; will rebuild if needed."
        case .trashes:
            "Trash folder (.Trashes) on external volumes. Contains files moved to trash from that volume."
        case .fsEvents:
            "File System Events log (.fseventsd). Used by Time Machine and Spotlight. Safe to remove from external volumes."
        case .temporaryItems:
            "Temporary files (.TemporaryItems) created during file operations. Safe to remove."
        }
    }

    /// The file pattern used to detect this metadata type.
    var filePattern: String {
        switch self {
        case .appleDouble:
            "._*"
        case .dsStore:
            ".DS_Store"
        case .spotlight:
            ".Spotlight-V100"
        case .trashes:
            ".Trashes"
        case .fsEvents:
            ".fseventsd"
        case .temporaryItems:
            ".TemporaryItems"
        }
    }

    /// The AppStorage key for this metadata type's enabled state.
    var storageKey: String {
        "clean\(rawValue.prefix(1).uppercased())\(rawValue.dropFirst())"
    }
}
