import SwiftUI

/// Main Settings view with NavigationSplitView layout.
struct SettingsView: View {
    @State private var selectedSection: SettingsSection? = .general
    @StateObject private var settingsStore = SettingsStore()
    @StateObject private var volumeSettingsStore = VolumeSettingsStore()
    @StateObject private var activityLogStore = ActivityLogStore.shared

    var body: some View {
        NavigationSplitView {
            SettingsSidebar(selection: $selectedSection)
        } detail: {
            if let section = selectedSection {
                detailView(for: section)
            } else {
                Text("Select a section")
                    .foregroundColor(.secondary)
            }
        }
        .frame(minWidth: 650, minHeight: 450)
        .navigationTitle("Katharsis Settings")
        .environmentObject(settingsStore)
        .environmentObject(volumeSettingsStore)
        .environmentObject(activityLogStore)
    }

    @ViewBuilder
    private func detailView(for section: SettingsSection) -> some View {
        switch section {
        case .general:
            GeneralSettingsView()
        case .volumes:
            VolumesSettingsView()
        case .metadataTypes:
            MetadataTypesView()
        case .activity:
            ActivityView()
        case .advanced:
            AdvancedSettingsView()
        }
    }
}

struct SettingsView_Previews: PreviewProvider {
    static var previews: some View {
        SettingsView()
    }
}
