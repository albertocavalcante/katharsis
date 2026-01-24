import SwiftUI

/// General settings section.
struct GeneralSettingsView: View {
    @EnvironmentObject var store: SettingsStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                // Header
                VStack(alignment: .leading, spacing: 4) {
                    Text("General")
                        .font(.title)
                        .fontWeight(.semibold)
                    Text("Configure how Katharsis runs and cleans your volumes.")
                        .foregroundColor(.secondary)
                }

                Divider()

                // Startup Section
                GroupBox {
                    VStack(alignment: .leading, spacing: 12) {
                        Toggle(isOn: $store.launchAtLogin) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Launch at Login")
                                Text("Start Katharsis automatically when you log in")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    .padding(.vertical, 4)
                } label: {
                    Label("Startup", systemImage: "power")
                }

                // Cleaning Behavior Section
                GroupBox {
                    VStack(alignment: .leading, spacing: 12) {
                        Toggle(isOn: $store.cleanOnMount) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Clean Automatically on Mount")
                                Text("Remove metadata files when an external volume is connected")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }

                        Divider()

                        Toggle(isOn: $store.moveToTrash) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Move to Trash")
                                Text("Move files to Trash instead of permanently deleting them")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    .padding(.vertical, 4)
                } label: {
                    Label("Cleaning", systemImage: "sparkles")
                }

                // Notifications Section
                GroupBox {
                    VStack(alignment: .leading, spacing: 12) {
                        Toggle(isOn: $store.showNotifications) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Show Notifications")
                                Text("Display notifications when files are cleaned")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    .padding(.vertical, 4)
                } label: {
                    Label("Notifications", systemImage: "bell")
                }

                Spacer()
            }
            .padding(20)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

struct GeneralSettingsView_Previews: PreviewProvider {
    static var previews: some View {
        GeneralSettingsView()
            .environmentObject(SettingsStore())
            .frame(width: 450, height: 400)
    }
}
