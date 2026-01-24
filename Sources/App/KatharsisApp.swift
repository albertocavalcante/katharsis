import SwiftUI

// Note: @main is in main.swift for CLI/GUI dispatch
struct KatharsisApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        Settings {
            SettingsView()
        }
    }
}

class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusBarController: StatusBarController?

    func applicationDidFinishLaunching(_: Notification) {
        statusBarController = StatusBarController()
    }
}
