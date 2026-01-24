import KatharsisCore
import SwiftUI

/// Advanced settings section.
struct AdvancedSettingsView: View {
    @EnvironmentObject var store: SettingsStore
    @State private var gitConfigStatus: GitConfigStatus = .unknown
    @State private var isCheckingGit = false
    @State private var showAddPathDialog = false
    @State private var newExcludedPath = ""

    enum GitConfigStatus {
        case unknown
        case configured
        case notConfigured
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                // Header
                VStack(alignment: .leading, spacing: 4) {
                    Text("Advanced")
                        .font(.title)
                        .fontWeight(.semibold)
                    Text("Advanced settings for power users.")
                        .foregroundColor(.secondary)
                }

                Divider()

                // Permissions (Full Disk Access)
                PermissionStatusView()

                // Safety Settings
                GroupBox {
                    VStack(alignment: .leading, spacing: 12) {
                        Toggle(isOn: $store.confirmBeforeCleaning) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Confirm Before Cleaning")
                                Text("Show a confirmation dialog before cleaning any files")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }

                        Divider()

                        Toggle(isOn: $store.logDetailedActivity) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Log Detailed Activity")
                                Text("Keep a detailed log of all cleaned files for undo capability")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    .padding(.vertical, 4)
                } label: {
                    Label("Safety", systemImage: "shield")
                }

                // Volume Watching
                GroupBox {
                    VStack(alignment: .leading, spacing: 12) {
                        Toggle(isOn: $store.watchNetworkVolumes) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Watch Network Volumes")
                                Text("Monitor network-attached storage (NAS) in addition to local volumes")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    .padding(.vertical, 4)
                } label: {
                    Label("Volume Watching", systemImage: "network")
                }

                // Git Configuration
                GroupBox {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Git Global Configuration")
                                Text("Configure git to ignore AppleDouble files globally")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }

                            Spacer()

                            gitStatusBadge

                            Button("Configure Git") {
                                configureGit()
                            }
                            .disabled(isCheckingGit)
                        }
                    }
                    .padding(.vertical, 4)
                } label: {
                    Label("Git Integration", systemImage: "arrow.triangle.branch")
                }

                // Excluded Paths
                GroupBox {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Excluded Paths")
                                .fontWeight(.medium)
                            Spacer()
                            Button(action: { showAddPathDialog = true }) {
                                Label("Add Path", systemImage: "plus")
                            }
                        }

                        Text("Files in these paths will never be cleaned")
                            .font(.caption)
                            .foregroundColor(.secondary)

                        if store.excludedPaths.isEmpty {
                            Text("No excluded paths")
                                .foregroundColor(.secondary)
                                .italic()
                                .frame(maxWidth: .infinity, alignment: .center)
                                .padding(.vertical, 8)
                        } else {
                            ForEach(store.excludedPaths, id: \.self) { path in
                                HStack {
                                    Image(systemName: "folder")
                                        .foregroundColor(.secondary)
                                    Text(path)
                                        .font(.caption)
                                        .lineLimit(1)
                                        .truncationMode(.middle)

                                    Spacer()

                                    Button(action: { store.removeExcludedPath(path) }) {
                                        Image(systemName: "xmark.circle.fill")
                                            .foregroundColor(.secondary)
                                    }
                                    .buttonStyle(.borderless)
                                }
                                .padding(.vertical, 2)
                            }
                        }
                    }
                    .padding(.vertical, 4)
                } label: {
                    Label("Exclusions", systemImage: "folder.badge.minus")
                }

                // Reset
                GroupBox {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Reset to Defaults")
                                Text("Reset all settings to their default values")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }

                            Spacer()

                            Button("Reset Settings", role: .destructive) {
                                resetToDefaults()
                            }
                        }
                    }
                    .padding(.vertical, 4)
                } label: {
                    Label("Reset", systemImage: "arrow.counterclockwise")
                }

                Spacer()
            }
            .padding(20)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear {
            checkGitConfiguration()
        }
        .sheet(isPresented: $showAddPathDialog) {
            addPathSheet
        }
    }

    @ViewBuilder
    private var gitStatusBadge: some View {
        switch gitConfigStatus {
        case .unknown:
            ProgressView()
                .controlSize(.small)
        case .configured:
            Label("Configured", systemImage: "checkmark.circle.fill")
                .font(.caption)
                .foregroundColor(.green)
        case .notConfigured:
            Label("Not Configured", systemImage: "exclamationmark.circle.fill")
                .font(.caption)
                .foregroundColor(.orange)
        }
    }

    private var addPathSheet: some View {
        VStack(spacing: 16) {
            Text("Add Excluded Path")
                .font(.headline)

            HStack {
                TextField("Path", text: $newExcludedPath)
                    .textFieldStyle(.roundedBorder)

                Button("Browse") {
                    browseForPath()
                }
            }

            HStack {
                Button("Cancel") {
                    showAddPathDialog = false
                    newExcludedPath = ""
                }
                .keyboardShortcut(.cancelAction)

                Button("Add") {
                    if !newExcludedPath.isEmpty {
                        store.addExcludedPath(newExcludedPath)
                        newExcludedPath = ""
                        showAddPathDialog = false
                    }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(newExcludedPath.isEmpty)
            }
        }
        .padding()
        .frame(width: 400)
    }

    private func checkGitConfiguration() {
        isCheckingGit = true
        DispatchQueue.global(qos: .userInitiated).async {
            let isConfigured = GitConfigurator.isConfigured()
            DispatchQueue.main.async {
                gitConfigStatus = isConfigured ? .configured : .notConfigured
                isCheckingGit = false
            }
        }
    }

    private func configureGit() {
        isCheckingGit = true
        DispatchQueue.global(qos: .userInitiated).async {
            let success = GitConfigurator.configure()
            DispatchQueue.main.async {
                gitConfigStatus = success ? .configured : .notConfigured
                isCheckingGit = false
            }
        }
    }

    private func browseForPath() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.message = "Select a folder to exclude from cleaning"

        if panel.runModal() == .OK, let url = panel.url {
            newExcludedPath = url.path
        }
    }

    private func resetToDefaults() {
        store.launchAtLogin = false
        store.cleanOnMount = true
        store.showNotifications = true
        store.moveToTrash = true
        store.cleanAppleDouble = true
        store.cleanDsStore = true
        store.cleanSpotlight = false
        store.cleanTrashes = false
        store.cleanFsEvents = false
        store.cleanTemporaryItems = true
        store.confirmBeforeCleaning = false
        store.logDetailedActivity = true
        store.watchNetworkVolumes = false
        store.excludedPaths = []
        store.saveExcludedPaths()
    }
}

struct AdvancedSettingsView_Previews: PreviewProvider {
    static var previews: some View {
        AdvancedSettingsView()
            .environmentObject(SettingsStore())
            .frame(width: 500, height: 600)
    }
}
