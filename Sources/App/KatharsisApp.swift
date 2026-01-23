import SwiftUI

// Note: @main is in main.swift for CLI/GUI dispatch
struct KatharsisApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        Settings {
            PreferencesView()
        }
    }
}

class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusBarController: StatusBarController?

    func applicationDidFinishLaunching(_: Notification) {
        statusBarController = StatusBarController()
    }
}

struct PreferencesView: View {
    var body: some View {
        TabView {
            GeneralPreferencesView()
                .tabItem {
                    Label("General", systemImage: "gear")
                }

            VolumesPreferencesView()
                .tabItem {
                    Label("Volumes", systemImage: "externaldrive")
                }
        }
        .frame(width: 450, height: 300)
    }
}

struct GeneralPreferencesView: View {
    @AppStorage("launchAtLogin") private var launchAtLogin = false
    @AppStorage("cleanOnMount") private var cleanOnMount = true
    @AppStorage("showNotifications") private var showNotifications = true
    @AppStorage("moveToTrash") private var moveToTrash = true

    var body: some View {
        Form {
            Toggle("Launch at login", isOn: $launchAtLogin)
            Toggle("Clean automatically on volume mount", isOn: $cleanOnMount)
            Toggle("Show notifications", isOn: $showNotifications)
            Toggle("Move to Trash instead of delete", isOn: $moveToTrash)
        }
        .padding()
    }
}

struct VolumesPreferencesView: View {
    var body: some View {
        VStack {
            Text("Watched Volumes")
                .font(.headline)
            Text("exFAT and FAT32 volumes will be monitored automatically")
                .foregroundColor(.secondary)
                .font(.caption)
            Spacer()
        }
        .padding()
    }
}
