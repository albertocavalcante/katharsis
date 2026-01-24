import SwiftUI

/// Metadata types configuration section.
struct MetadataTypesView: View {
    @EnvironmentObject var store: SettingsStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                // Header
                VStack(alignment: .leading, spacing: 4) {
                    Text("Metadata Types")
                        .font(.title)
                        .fontWeight(.semibold)
                    Text("Choose which types of macOS metadata files to clean from external volumes.")
                        .foregroundColor(.secondary)
                }

                Divider()

                // Info banner
                HStack(spacing: 12) {
                    Image(systemName: "info.circle.fill")
                        .foregroundColor(.blue)
                        .font(.title2)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Safe to Remove")
                            .fontWeight(.medium)
                        Text(
                            "These files are created by macOS and can be safely removed from external volumes. They will be recreated automatically if needed."
                        )
                        .font(.caption)
                        .foregroundColor(.secondary)
                    }
                }
                .padding()
                .background(Color.blue.opacity(0.1))
                .cornerRadius(8)

                // Metadata type list
                VStack(spacing: 12) {
                    ForEach(MetadataType.allCases) { type in
                        MetadataTypeRow(type: type, isEnabled: binding(for: type))
                    }
                }

                // Summary
                GroupBox {
                    HStack {
                        Label("Enabled Types", systemImage: "checkmark.circle.fill")
                        Spacer()
                        Text("\(store.enabledMetadataTypes.count) of \(MetadataType.allCases.count)")
                            .foregroundColor(.secondary)
                    }
                }

                Spacer()
            }
            .padding(20)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func binding(for type: MetadataType) -> Binding<Bool> {
        Binding(
            get: { store.isMetadataTypeEnabled(type) },
            set: { store.setMetadataTypeEnabled(type, enabled: $0) }
        )
    }
}

/// Row for displaying a metadata type with toggle.
struct MetadataTypeRow: View {
    let type: MetadataType
    @Binding var isEnabled: Bool
    @State private var isHovering = false

    var body: some View {
        GroupBox {
            HStack(spacing: 12) {
                // Icon
                Image(systemName: type.systemImage)
                    .font(.title2)
                    .foregroundColor(isEnabled ? .accentColor : .secondary)
                    .frame(width: 32)

                // Info
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(type.displayName)
                            .fontWeight(.medium)

                        Text(type.filePattern)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.secondary.opacity(0.2))
                            .cornerRadius(4)
                    }

                    Text(type.description)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(isHovering ? nil : 2)
                }

                Spacer()

                // Toggle
                Toggle("", isOn: $isEnabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
            }
            .padding(.vertical, 4)
        }
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.15)) {
                isHovering = hovering
            }
        }
    }
}

struct MetadataTypesView_Previews: PreviewProvider {
    static var previews: some View {
        MetadataTypesView()
            .environmentObject(SettingsStore())
            .frame(width: 500, height: 600)
    }
}
