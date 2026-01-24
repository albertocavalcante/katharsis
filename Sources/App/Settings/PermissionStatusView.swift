import KatharsisCore
import SwiftUI

/// View showing the current Full Disk Access permission status.
struct PermissionStatusView: View {
    @State private var status: PermissionChecker.Status = .unknown
    @State private var isChecking = false

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Full Disk Access")
                            .font(.headline)
                        Text("Required to access some protected folders and clean all metadata files")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }

                    Spacer()

                    statusBadge

                    Button("Check Status") {
                        checkStatus()
                    }
                    .disabled(isChecking)
                }

                if status == .denied || status == .unknown {
                    permissionNeededBanner
                }
            }
            .padding(.vertical, 4)
        } label: {
            Label("Permissions", systemImage: "lock.shield")
        }
        .onAppear {
            checkStatus()
        }
    }

    @ViewBuilder
    private var statusBadge: some View {
        if isChecking {
            ProgressView()
                .controlSize(.small)
        } else {
            switch status {
            case .granted:
                Label("Granted", systemImage: "checkmark.circle.fill")
                    .font(.caption)
                    .foregroundColor(.green)
            case .denied:
                Label("Not Granted", systemImage: "xmark.circle.fill")
                    .font(.caption)
                    .foregroundColor(.red)
            case .unknown:
                Label("Unknown", systemImage: "questionmark.circle.fill")
                    .font(.caption)
                    .foregroundColor(.orange)
            }
        }
    }

    private var permissionNeededBanner: some View {
        VStack(alignment: .leading, spacing: 8) {
            Divider()

            HStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundColor(.orange)
                    .font(.title2)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Permission Required")
                        .fontWeight(.medium)
                    Text("Katharsis needs Full Disk Access to clean metadata from protected locations.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Spacer()

                Button("Grant Access") {
                    openSettings()
                }
                .buttonStyle(.borderedProminent)
            }

            // Instructions
            instructionsView
        }
    }

    private var instructionsView: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("How to grant Full Disk Access:")
                .font(.caption)
                .fontWeight(.medium)

            VStack(alignment: .leading, spacing: 4) {
                instructionStep(1, "Click 'Grant Access' to open System Settings")
                instructionStep(2, "Click the lock icon and authenticate")
                instructionStep(3, "Find 'Katharsis' in the list and enable it")
                instructionStep(4, "If Katharsis isn't listed, click '+' to add it")
            }
        }
        .padding(8)
        .background(Color.secondary.opacity(0.1))
        .cornerRadius(6)
    }

    private func instructionStep(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Text("\(number).")
                .font(.caption)
                .foregroundColor(.secondary)
                .frame(width: 16, alignment: .trailing)
            Text(text)
                .font(.caption)
                .foregroundColor(.secondary)
        }
    }

    private func checkStatus() {
        isChecking = true
        DispatchQueue.global(qos: .userInitiated).async {
            let newStatus = PermissionChecker.fullDiskAccessStatus()
            DispatchQueue.main.async {
                status = newStatus
                isChecking = false
            }
        }
    }

    private func openSettings() {
        PermissionChecker.openFullDiskAccessSettings()
    }
}

/// Compact permission status indicator for use in other views.
struct PermissionStatusIndicator: View {
    @State private var status: PermissionChecker.Status = .unknown

    var showLabel: Bool = true

    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(statusColor)
                .frame(width: 8, height: 8)

            if showLabel {
                Text(statusText)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .onAppear {
            // Use async to avoid blocking main thread
            DispatchQueue.global(qos: .userInitiated).async {
                let newStatus = PermissionChecker.fullDiskAccessStatus()
                DispatchQueue.main.async {
                    status = newStatus
                }
            }
        }
    }

    private var statusColor: Color {
        switch status {
        case .granted:
            .green
        case .denied:
            .red
        case .unknown:
            .orange
        }
    }

    private var statusText: String {
        switch status {
        case .granted:
            "FDA Granted"
        case .denied:
            "FDA Needed"
        case .unknown:
            "FDA Unknown"
        }
    }
}

/// Alert-style prompt for requesting permissions.
struct PermissionPromptView: View {
    @Binding var isPresented: Bool
    var onGrantAccess: () -> Void = {}

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "lock.shield.fill")
                .font(.system(size: 48))
                .foregroundColor(.accentColor)

            Text("Full Disk Access Required")
                .font(.headline)

            Text(
                "Katharsis needs Full Disk Access to clean metadata files from protected locations like Spotlight indexes and some system folders."
            )
            .font(.body)
            .foregroundColor(.secondary)
            .multilineTextAlignment(.center)

            Divider()

            HStack(spacing: 12) {
                Button("Not Now") {
                    isPresented = false
                }
                .keyboardShortcut(.cancelAction)

                Button("Open Settings") {
                    PermissionChecker.openFullDiskAccessSettings()
                    onGrantAccess()
                    isPresented = false
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(24)
        .frame(width: 400)
    }
}

struct PermissionStatusView_Previews: PreviewProvider {
    static var previews: some View {
        PermissionStatusView()
            .padding()
            .frame(width: 500)
    }
}
