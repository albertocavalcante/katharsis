import SwiftUI

/// Activity log section showing cleaning history.
struct ActivityView: View {
    @EnvironmentObject var activityLogStore: ActivityLogStore
    @State private var selectedTimeFilter: TimeFilter = .all
    @State private var showClearConfirmation = false

    enum TimeFilter: String, CaseIterable, Identifiable {
        case today = "Today"
        case week = "This Week"
        case month = "This Month"
        case all = "All Time"

        var id: String { rawValue }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Stats bar
            statsBar

            Divider()

            // Filter and actions
            HStack {
                Picker("Time", selection: $selectedTimeFilter) {
                    ForEach(TimeFilter.allCases) { filter in
                        Text(filter.rawValue).tag(filter)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 300)

                Spacer()

                Button(role: .destructive, action: { showClearConfirmation = true }) {
                    Label("Clear All", systemImage: "trash")
                }
                .disabled(activityLogStore.events.isEmpty)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)

            Divider()

            // Event list
            if filteredEvents.isEmpty {
                emptyState
            } else {
                eventList
            }
        }
        .confirmationDialog(
            "Clear Activity Log",
            isPresented: $showClearConfirmation,
            titleVisibility: .visible
        ) {
            Button("Clear All Events", role: .destructive) {
                activityLogStore.clearAllEvents()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This will permanently remove all activity history. This cannot be undone.")
        }
    }

    private var statsBar: some View {
        HStack(spacing: 24) {
            StatCard(
                title: "Total Cleaned",
                value: "\(activityLogStore.totalFilesCleaned)",
                systemImage: "checkmark.circle.fill",
                color: .green
            )

            StatCard(
                title: "Space Saved",
                value: ByteCountFormatter.string(
                    fromByteCount: activityLogStore.totalSpaceSaved,
                    countStyle: .file
                ),
                systemImage: "internaldrive",
                color: .blue
            )

            StatCard(
                title: "Today",
                value: "\(activityLogStore.recentEvents.count) events",
                systemImage: "calendar",
                color: .orange
            )
        }
        .padding(16)
        .background(Color(nsColor: .controlBackgroundColor))
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "clock.badge.checkmark")
                .font(.system(size: 48))
                .foregroundColor(.secondary)

            Text("No Activity Yet")
                .font(.headline)
                .foregroundColor(.secondary)

            Text("Cleaning events will appear here as they happen")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var eventList: some View {
        List {
            ForEach(filteredEvents) { event in
                EventRow(event: event)
            }
        }
        .listStyle(.plain)
    }

    private var filteredEvents: [CleaningEvent] {
        let now = Date()
        let calendar = Calendar.current

        switch selectedTimeFilter {
        case .today:
            return activityLogStore.events.filter { calendar.isDateInToday($0.timestamp) }
        case .week:
            let weekAgo = calendar.date(byAdding: .day, value: -7, to: now)!
            return activityLogStore.events.filter { $0.timestamp > weekAgo }
        case .month:
            let monthAgo = calendar.date(byAdding: .month, value: -1, to: now)!
            return activityLogStore.events.filter { $0.timestamp > monthAgo }
        case .all:
            return activityLogStore.events
        }
    }
}

/// Statistics card for the activity header.
struct StatCard: View {
    let title: String
    let value: String
    let systemImage: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .foregroundColor(color)
                Text(title)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            Text(value)
                .font(.title2)
                .fontWeight(.semibold)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Row for displaying a cleaning event.
struct EventRow: View {
    let event: CleaningEvent
    @EnvironmentObject var activityLogStore: ActivityLogStore
    @State private var isExpanded = false
    @State private var showUndoConfirmation = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Main row
            HStack {
                // Auto/manual indicator
                Image(systemName: event.wasAutomatic ? "bolt.fill" : "hand.tap.fill")
                    .foregroundColor(event.wasAutomatic ? .yellow : .blue)
                    .frame(width: 20)

                VStack(alignment: .leading, spacing: 2) {
                    Text(event.volumeName)
                        .fontWeight(.medium)
                    Text(event.timestamp, style: .relative)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Spacer()

                Text(event.summary)
                    .foregroundColor(.secondary)

                // Undo button
                if event.undoableCount > 0 {
                    Button(action: { showUndoConfirmation = true }) {
                        Label("Undo", systemImage: "arrow.uturn.backward")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                // Expand button
                Button(action: { withAnimation { isExpanded.toggle() } }) {
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                }
                .buttonStyle(.borderless)
            }

            // Expanded detail
            if isExpanded {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(event.filesDeleted.prefix(20)) { file in
                        HStack(spacing: 8) {
                            Image(systemName: file.fileType.systemImage)
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .frame(width: 16)

                            Text(file.fileName)
                                .font(.caption)
                                .foregroundColor(.secondary)

                            Spacer()

                            Text(ByteCountFormatter.string(
                                fromByteCount: file.sizeBytes,
                                countStyle: .file
                            ))
                            .font(.caption)
                            .foregroundColor(.secondary)

                            if file.canUndo {
                                Image(systemName: "arrow.uturn.backward.circle")
                                    .font(.caption)
                                    .foregroundColor(.green)
                            }
                        }
                    }

                    if event.filesDeleted.count > 20 {
                        Text("... and \(event.filesDeleted.count - 20) more files")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .italic()
                    }
                }
                .padding(.leading, 28)
                .padding(.top, 4)
            }
        }
        .padding(.vertical, 4)
        .confirmationDialog(
            "Undo Cleaning",
            isPresented: $showUndoConfirmation,
            titleVisibility: .visible
        ) {
            Button("Restore \(event.undoableCount) Files") {
                _ = activityLogStore.undoEvent(event)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(
                "This will restore \(event.undoableCount) file(s) from Trash to their original location on \(event.volumeName)."
            )
        }
    }
}

struct ActivityView_Previews: PreviewProvider {
    static var previews: some View {
        ActivityView()
            .environmentObject(ActivityLogStore.shared)
            .frame(width: 550, height: 400)
    }
}
