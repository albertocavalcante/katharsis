import Foundation

/// Sections available in the Settings sidebar.
enum SettingsSection: String, CaseIterable, Identifiable {
    case general
    case volumes
    case metadataTypes
    case activity
    case advanced

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general:
            "General"
        case .volumes:
            "Volumes"
        case .metadataTypes:
            "Metadata Types"
        case .activity:
            "Activity"
        case .advanced:
            "Advanced"
        }
    }

    var systemImage: String {
        switch self {
        case .general:
            "gear"
        case .volumes:
            "externaldrive"
        case .metadataTypes:
            "doc.badge.gearshape"
        case .activity:
            "clock"
        case .advanced:
            "slider.horizontal.3"
        }
    }
}
