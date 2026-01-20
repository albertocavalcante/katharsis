import AppKit
import SwiftUI
import UserNotifications

class StatusBarController {
    private var statusItem: NSStatusItem
    private var volumeWatcher: VolumeWatcher?
    private var monitors: [String: FSEventsMonitor] = [:]
    private var cleanedCount: Int = 0

    /// Check if we can use UserNotifications (requires proper app bundle)
    private var canUseNotifications: Bool {
        Bundle.main.bundleIdentifier != nil
    }

    init() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "sparkles", accessibilityDescription: "Katharsis")
        }

        setupMenu()
        startWatching()
        requestNotificationPermission()
    }

    private func setupMenu() {
        let menu = NSMenu()

        let titleItem = NSMenuItem(title: "Katharsis", action: nil, keyEquivalent: "")
        titleItem.isEnabled = false
        menu.addItem(titleItem)

        menu.addItem(NSMenuItem.separator())

        let statsItem = NSMenuItem(title: "Cleaned: \(cleanedCount) files", action: nil, keyEquivalent: "")
        statsItem.isEnabled = false
        statsItem.tag = 100 // Tag for updating later
        menu.addItem(statsItem)

        menu.addItem(NSMenuItem.separator())

        let cleanItem = NSMenuItem(title: "Clean All Volumes Now", action: #selector(cleanAllVolumes), keyEquivalent: "k")
        cleanItem.target = self
        menu.addItem(cleanItem)

        menu.addItem(NSMenuItem.separator())

        // Configure submenu
        let configMenu = NSMenu()

        let gitItem = NSMenuItem(title: "Configure Git", action: #selector(configureGit), keyEquivalent: "")
        gitItem.target = self
        configMenu.addItem(gitItem)

        let vscodeItem = NSMenuItem(title: "Configure VS Code", action: #selector(configureVSCode), keyEquivalent: "")
        vscodeItem.target = self
        configMenu.addItem(vscodeItem)

        let configMenuItem = NSMenuItem(title: "Configure Tools", action: nil, keyEquivalent: "")
        configMenuItem.submenu = configMenu
        menu.addItem(configMenuItem)

        menu.addItem(NSMenuItem.separator())

        let prefsItem = NSMenuItem(title: "Preferences...", action: #selector(openPreferences), keyEquivalent: ",")
        prefsItem.target = self
        menu.addItem(prefsItem)

        let quitItem = NSMenuItem(title: "Quit Katharsis", action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
    }

    private func startWatching() {
        volumeWatcher = VolumeWatcher(
            onMount: { [weak self] volume in
                self?.handleVolumeMount(volume)
            },
            onUnmount: { [weak self] volume in
                self?.handleVolumeUnmount(volume)
            }
        )
        volumeWatcher?.startWatching()
    }

    private func handleVolumeMount(_ volume: MountedVolume) {
        guard volume.isExFATOrFAT32 else { return }

        print("[Katharsis] Watching volume: \(volume.name) at \(volume.path)")

        let monitor = FSEventsMonitor(path: volume.path) { [weak self] path in
            self?.handleFileCreated(path)
        }
        monitor.start()
        monitors[volume.path] = monitor

        // Clean on mount if enabled
        if UserDefaults.standard.bool(forKey: "cleanOnMount") {
            cleanVolume(at: volume.path)
        }
    }

    private func handleVolumeUnmount(_ volume: MountedVolume) {
        print("[Katharsis] Stopped watching: \(volume.name)")
        monitors[volume.path]?.stop()
        monitors.removeValue(forKey: volume.path)
    }

    private func handleFileCreated(_ path: String) {
        let url = URL(fileURLWithPath: path)
        let filename = url.lastPathComponent

        guard filename.hasPrefix("._") else { return }
        guard AppleDoubleDetector.isAppleDouble(at: path) else { return }

        Cleaner.clean(path: path, moveToTrash: UserDefaults.standard.bool(forKey: "moveToTrash"))
        cleanedCount += 1
        updateStats()
    }

    private func cleanVolume(at path: String) {
        let count = Cleaner.cleanDirectory(at: path, moveToTrash: UserDefaults.standard.bool(forKey: "moveToTrash"))
        cleanedCount += count
        updateStats()

        if UserDefaults.standard.bool(forKey: "showNotifications") && count > 0 {
            showNotification(title: "Katharsis", body: "Cleaned \(count) AppleDouble files")
        }
    }

    private func updateStats() {
        if let menu = statusItem.menu,
           let statsItem = menu.item(withTag: 100) {
            statsItem.title = "Cleaned: \(cleanedCount) files"
        }
    }

    private func showNotification(title: String, body: String) {
        // Fall back to console when running as unbundled executable (swift run)
        guard canUseNotifications else {
            print("[Katharsis] \(title): \(body)")
            return
        }

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: UUID().uuidString,
            content: content,
            trigger: nil
        )

        UNUserNotificationCenter.current().add(request) { error in
            if let error = error {
                print("[Katharsis] Notification error: \(error.localizedDescription)")
            }
        }
    }

    private func requestNotificationPermission() {
        // Skip when running as unbundled executable (swift run)
        guard canUseNotifications else {
            print("[Katharsis] Notifications unavailable (no bundle identifier)")
            return
        }

        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, error in
            if let error = error {
                print("[Katharsis] Notification permission error: \(error.localizedDescription)")
            }
        }
    }

    @objc private func cleanAllVolumes() {
        for path in monitors.keys {
            cleanVolume(at: path)
        }
    }

    @objc private func configureGit() {
        let result = GitConfigurator.configure()
        showNotification(title: "Katharsis", body: result ? "Git configured successfully" : "Git configuration failed")
    }

    @objc private func configureVSCode() {
        let result = VSCodeConfigurator.configure()
        showNotification(title: "Katharsis", body: result ? "VS Code configured successfully" : "VS Code configuration failed")
    }

    @objc private func openPreferences() {
        NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
