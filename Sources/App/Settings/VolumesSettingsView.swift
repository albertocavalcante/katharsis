import KatharsisCore
import SwiftUI

/// Volume settings section with per-volume configuration.
struct VolumesSettingsView: View {
    @EnvironmentObject var volumeSettingsStore: VolumeSettingsStore
    @State private var selectedVolume: MountedVolume?
    @State private var mountedVolumes: [MountedVolume] = []

    var body: some View {
        HSplitView {
            // Left: Volume list
            volumeList
                .frame(minWidth: 200, maxWidth: 250)

            // Right: Volume detail
            volumeDetail
                .frame(minWidth: 300)
        }
        .onAppear {
            refreshVolumes()
        }
    }

    private var volumeList: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            HStack {
                Text("Volumes")
                    .font(.headline)
                Spacer()
                Button(action: refreshVolumes) {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.borderless)
                .help("Refresh volume list")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            Divider()

            if mountedVolumes.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "externaldrive.badge.questionmark")
                        .font(.largeTitle)
                        .foregroundColor(.secondary)
                    Text("No external volumes")
                        .font(.headline)
                        .foregroundColor(.secondary)
                    Text("Connect an exFAT or FAT32 volume")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(mountedVolumes, id: \.path, selection: $selectedVolume) { volume in
                    VolumeListRow(volume: volume)
                        .tag(volume)
                }
                .listStyle(.plain)
            }
        }
        .background(Color(nsColor: .controlBackgroundColor))
    }

    @ViewBuilder
    private var volumeDetail: some View {
        if let volume = selectedVolume {
            VolumeDetailView(volume: volume)
        } else {
            VStack(spacing: 12) {
                Image(systemName: "externaldrive")
                    .font(.system(size: 48))
                    .foregroundColor(.secondary)
                Text("Select a volume")
                    .font(.headline)
                    .foregroundColor(.secondary)
                Text("Choose a volume from the list to configure its cleaning behavior")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding()
        }
    }

    private func refreshVolumes() {
        mountedVolumes = VolumeWatcher.getMountedVolumes().filter(\.isExFATOrFAT32)
        if selectedVolume == nil, let first = mountedVolumes.first {
            selectedVolume = first
        }
    }
}

/// Row for displaying a volume in the list.
struct VolumeListRow: View {
    let volume: MountedVolume
    @EnvironmentObject var volumeSettingsStore: VolumeSettingsStore

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "externaldrive.fill")
                .foregroundColor(.accentColor)

            VStack(alignment: .leading, spacing: 2) {
                Text(volume.name)
                    .fontWeight(.medium)
                Text(volume.fileSystemType)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Spacer()

            // Behavior indicator
            let behavior = volumeSettingsStore.behavior(for: volume.uuid ?? "", volumeName: volume.name)
            Image(systemName: behavior.systemImage)
                .foregroundColor(behaviorColor(for: behavior))
                .font(.caption)
        }
        .padding(.vertical, 4)
    }

    private func behaviorColor(for behavior: VolumeCleanBehavior) -> Color {
        switch behavior {
        case .automatic:
            .green
        case .ask:
            .orange
        case .manual:
            .blue
        case .ignore:
            .secondary
        }
    }
}

/// Detail view for a selected volume.
struct VolumeDetailView: View {
    let volume: MountedVolume
    @EnvironmentObject var volumeSettingsStore: VolumeSettingsStore
    @State private var selectedBehavior: VolumeCleanBehavior = .automatic

    private var volumeUUID: String {
        volume.uuid ?? volume.path
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Volume header
                HStack(spacing: 12) {
                    Image(systemName: "externaldrive.fill")
                        .font(.system(size: 36))
                        .foregroundColor(.accentColor)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(volume.name)
                            .font(.title2)
                            .fontWeight(.semibold)
                        Text("\(volume.fileSystemType) • \(volume.path)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }

                Divider()

                // Behavior picker
                GroupBox {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Cleaning Behavior")
                            .font(.headline)

                        ForEach(VolumeCleanBehavior.allCases) { behavior in
                            BehaviorRadioButton(
                                behavior: behavior,
                                isSelected: selectedBehavior == behavior
                            ) {
                                selectedBehavior = behavior
                                volumeSettingsStore.updateSettings(
                                    for: volumeUUID,
                                    volumeName: volume.name,
                                    behavior: behavior
                                )
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }

                // Stats
                if let settings = volumeSettingsStore.settings(for: volumeUUID) {
                    GroupBox {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Statistics")
                                .font(.headline)

                            HStack {
                                Label("Files Cleaned", systemImage: "checkmark.circle")
                                Spacer()
                                Text("\(settings.totalFilesCleaned)")
                                    .foregroundColor(.secondary)
                            }

                            if let lastCleaned = settings.lastCleaned {
                                HStack {
                                    Label("Last Cleaned", systemImage: "clock")
                                    Spacer()
                                    Text(lastCleaned, style: .relative)
                                        .foregroundColor(.secondary)
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                Spacer()
            }
            .padding(20)
        }
        .onAppear {
            selectedBehavior = volumeSettingsStore.behavior(for: volumeUUID, volumeName: volume.name)
        }
        .onChange(of: volume.path) { _ in
            selectedBehavior = volumeSettingsStore.behavior(for: volumeUUID, volumeName: volume.name)
        }
    }
}

/// Radio button for behavior selection.
struct BehaviorRadioButton: View {
    let behavior: VolumeCleanBehavior
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: isSelected ? "circle.inset.filled" : "circle")
                    .foregroundColor(isSelected ? .accentColor : .secondary)

                Image(systemName: behavior.systemImage)
                    .foregroundColor(isSelected ? .accentColor : .secondary)
                    .frame(width: 20)

                VStack(alignment: .leading, spacing: 2) {
                    Text(behavior.displayName)
                        .fontWeight(isSelected ? .medium : .regular)
                    Text(behavior.description)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Spacer()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.vertical, 4)
    }
}

struct VolumesSettingsView_Previews: PreviewProvider {
    static var previews: some View {
        VolumesSettingsView()
            .environmentObject(VolumeSettingsStore())
            .frame(width: 550, height: 400)
    }
}
