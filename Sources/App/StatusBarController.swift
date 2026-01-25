import AppKit
import KatharsisCore
import SwiftUI
import UserNotifications

@MainActor
class StatusBarController: NSObject {
    private var statusItem: NSStatusItem
    private var volumeWatcher: VolumeWatcher?
    private var monitors: [String: FSEventsMonitor] = [:]
    private var cleanedCount: Int = 0
    private var fixedReposCount: Int = 0
    private let volumeSettingsStore = VolumeSettingsStore()
    private let activityLogStore = ActivityLogStore.shared
    private let settingsStore = SettingsStore()

    /// Cached FDA status to avoid blocking main thread
    private var cachedFDAStatus: PermissionChecker.Status?

    /// Settings window (for unbundled execution)
    private var settingsWindow: NSWindow?

    /// Whether the app is running as a bundled .app (required for notifications)
    private var isBundledApp: Bool {
        Bundle.main.bundleIdentifier != nil
    }

    /// Persisted flag to avoid repeatedly prompting for FDA
    private var hasShownFDAPrompt: Bool {
        get { UserDefaults.standard.bool(forKey: "hasShownFDAPrompt") }
        set { UserDefaults.standard.set(newValue, forKey: "hasShownFDAPrompt") }
    }

    override init() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        super.init()

        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "sparkles", accessibilityDescription: "Katharsis")
            // Enable drag & drop on the status bar button
            button.window?.registerForDraggedTypes([.fileURL])
            button.window?.delegate = self
        }

        setupMenu()
        setupDragAndDrop()
        startWatching()
        requestNotificationPermission()

        // Check FDA status async to avoid blocking main thread
        refreshFDAStatusAsync()

        // Prompt for FDA after a delay if needed
        DispatchQueue.main.asyncAfter(deadline: .now() + 5.0) { [weak self] in
            self?.checkAndPromptForFDA()
        }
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

        let repoStatsItem = NSMenuItem(title: "Fixed repos: \(fixedReposCount)", action: nil, keyEquivalent: "")
        repoStatsItem.isEnabled = false
        repoStatsItem.tag = 101 // Tag for updating later
        menu.addItem(repoStatsItem)

        // FDA Status (will be updated async)
        let fdaStatusItem = NSMenuItem(title: "Full Disk Access: ...", action: nil, keyEquivalent: "")
        fdaStatusItem.isEnabled = false
        fdaStatusItem.tag = 102 // Tag for updating
        menu.addItem(fdaStatusItem)

        menu.addItem(NSMenuItem.separator())

        // Grant FDA menu item (always add, will be hidden if not needed after async check)
        let grantFDAItem = NSMenuItem(
            title: "Grant Full Disk Access...",
            action: #selector(openFDASettings),
            keyEquivalent: ""
        )
        grantFDAItem.target = self
        grantFDAItem.tag = 103 // Tag for showing/hiding
        grantFDAItem.isHidden = true // Hidden until we know FDA status
        menu.addItem(grantFDAItem)

        let fdaSeparator = NSMenuItem.separator()
        fdaSeparator.tag = 104
        fdaSeparator.isHidden = true
        menu.addItem(fdaSeparator)

        // Git Repository Fix section
        let fixItem = NSMenuItem(
            title: "Fix Git Repository...",
            action: #selector(fixGitRepository),
            keyEquivalent: "f"
        )
        fixItem.target = self
        menu.addItem(fixItem)

        let scanItem = NSMenuItem(title: "Scan Workspace...", action: #selector(scanWorkspace), keyEquivalent: "F")
        scanItem.keyEquivalentModifierMask = [.command, .shift]
        scanItem.target = self
        menu.addItem(scanItem)

        menu.addItem(NSMenuItem.separator())

        let cleanItem = NSMenuItem(
            title: "Clean All Volumes Now",
            action: #selector(cleanAllVolumes),
            keyEquivalent: "k"
        )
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

    private func setupDragAndDrop() {
        // Register the status item button for drag & drop
        if let button = statusItem.button {
            let dragView = DragDestinationView(frame: button.bounds) { [weak self] urls in
                self?.handleDroppedURLs(urls)
            }
            dragView.autoresizingMask = [.width, .height]
            button.addSubview(dragView)
        }
    }

    private func handleDroppedURLs(_ urls: [URL]) {
        for url in urls {
            let path = url.path
            if GitVerifier.isGitRepository(at: path) {
                fixGitRepositoryAtPath(path)
            } else {
                // Scan as workspace
                let results = GitRepoCleaner.scanWorkspace(at: path, maxDepth: 3)
                if results.isEmpty {
                    showNotification(
                        title: "Katharsis",
                        body: "No corrupted git repos found in \(url.lastPathComponent)"
                    )
                } else {
                    for result in results {
                        fixGitRepositoryAtPath(result.repoPath)
                    }
                }
            }
        }
    }

    private func startWatching() {
        volumeWatcher = VolumeWatcher(
            onMount: { [weak self] volume in
                Task { @MainActor in
                    self?.handleVolumeMount(volume)
                }
            },
            onUnmount: { [weak self] volume in
                Task { @MainActor in
                    self?.handleVolumeUnmount(volume)
                }
            }
        )
        volumeWatcher?.startWatching()
    }

    private func handleVolumeMount(_ volume: MountedVolume) {
        guard volume.isExFATOrFAT32 else { return }

        Log.app.info("Watching volume: \(volume.name) at \(volume.path)")

        let monitor = FSEventsMonitor(path: volume.path, configuration: .default) { [weak self] paths in
            Task { @MainActor in
                for path in paths {
                    self?.handleFileCreated(path, volumeName: volume.name)
                }
            }
        }
        monitor.start()
        monitors[volume.path] = monitor

        // Check per-volume behavior
        let volumeUUID = volume.uuid ?? volume.path
        let behavior = volumeSettingsStore.behavior(for: volumeUUID, volumeName: volume.name)

        switch behavior {
        case .automatic:
            // Clean on background thread to avoid blocking UI
            // Capture settings before spawning task to avoid MainActor hop
            let moveToTrash = settingsStore.moveToTrash
            let logDetailedActivity = settingsStore.logDetailedActivity
            let showNotifications = settingsStore.showNotifications
            let volumeCopy = volume
            Task.detached(priority: .userInitiated) { [weak self] in
                await self?.cleanVolumeInBackground(
                    volumeCopy,
                    moveToTrash: moveToTrash,
                    logDetailedActivity: logDetailedActivity,
                    showNotifications: showNotifications
                )
            }
        case .ask:
            // Show notification asking if user wants to clean
            showCleanPromptNotification(for: volume)
        case .manual:
            // Do nothing, user will trigger manually
            if settingsStore.showNotifications {
                showNotification(title: "Katharsis", body: "\(volume.name) mounted (manual clean mode)")
            }
        case .ignore:
            // Do nothing
            break
        }
    }

    private func handleVolumeUnmount(_ volume: MountedVolume) {
        Log.app.info("Stopped watching: \(volume.name)")
        monitors[volume.path]?.stop()
        monitors.removeValue(forKey: volume.path)
    }

    private func handleFileCreated(_ path: String, volumeName: String) {
        let url = URL(fileURLWithPath: path)
        let filename = url.lastPathComponent

        guard filename.hasPrefix("._") else { return }
        guard AppleDoubleDetector.isAppleDouble(at: path) else { return }

        let result = Cleaner.cleanWithResult(path: path, moveToTrash: settingsStore.moveToTrash)
        if result.success {
            cleanedCount += 1
            updateStats()

            // Log to activity store
            if settingsStore.logDetailedActivity {
                let deletedFile = DeletedFile(
                    originalPath: result.originalPath,
                    trashPath: result.trashPath,
                    fileType: .appleDouble,
                    sizeBytes: result.sizeBytes
                )
                let event = CleaningEvent(
                    volumeName: volumeName,
                    volumePath: url.deletingLastPathComponent().path,
                    filesDeleted: [deletedFile],
                    wasAutomatic: true
                )
                activityLogStore.logEvent(event)
            }
        }
    }

    private func cleanVolume(_ volume: MountedVolume) {
        cleanVolumeAtPath(volume.path, volumeName: volume.name, volumeUUID: volume.uuid)
    }

    /// Performs volume cleaning off the main actor.
    /// Heavy work (file system operations) runs on the calling thread,
    /// then UI updates are dispatched to MainActor.
    private nonisolated func cleanVolumeInBackground(
        _ volume: MountedVolume,
        moveToTrash: Bool,
        logDetailedActivity: Bool,
        showNotifications: Bool
    ) async {
        let results = Cleaner.cleanDirectoryWithResults(at: volume.path, moveToTrash: moveToTrash)
        let successfulResults = results.filter(\.success)
        let count = successfulResults.count

        // Update UI on MainActor
        await MainActor.run { [weak self] in
            guard let self else { return }

            cleanedCount += count
            updateStats()

            // Record in volume settings
            if let uuid = volume.uuid {
                volumeSettingsStore.recordCleaning(for: uuid, volumeName: volume.name, filesCleaned: count)
            }

            // Log to activity store
            if logDetailedActivity, !successfulResults.isEmpty {
                let deletedFiles = successfulResults.map { result in
                    DeletedFile(
                        originalPath: result.originalPath,
                        trashPath: result.trashPath,
                        fileType: .appleDouble,
                        sizeBytes: result.sizeBytes
                    )
                }
                let event = CleaningEvent(
                    volumeName: volume.name,
                    volumePath: volume.path,
                    filesDeleted: deletedFiles,
                    wasAutomatic: true
                )
                activityLogStore.logEvent(event)
            }

            if showNotifications, count > 0 {
                showNotification(title: "Katharsis", body: "Cleaned \(count) AppleDouble files from \(volume.name)")
            }
        }
    }

    private func cleanVolumeAtPath(_ path: String, volumeName: String, volumeUUID: String?) {
        // This may be called from a background thread
        let moveToTrash = settingsStore.moveToTrash
        let logDetailedActivity = settingsStore.logDetailedActivity
        let showNotifications = settingsStore.showNotifications

        let results = Cleaner.cleanDirectoryWithResults(at: path, moveToTrash: moveToTrash)
        let successfulResults = results.filter(\.success)
        let count = successfulResults.count

        // Update UI on main thread
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }

            cleanedCount += count
            updateStats()

            // Record in volume settings
            if let uuid = volumeUUID {
                volumeSettingsStore.recordCleaning(for: uuid, volumeName: volumeName, filesCleaned: count)
            }

            // Log to activity store
            if logDetailedActivity, !successfulResults.isEmpty {
                let deletedFiles = successfulResults.map { result in
                    DeletedFile(
                        originalPath: result.originalPath,
                        trashPath: result.trashPath,
                        fileType: .appleDouble,
                        sizeBytes: result.sizeBytes
                    )
                }
                let event = CleaningEvent(
                    volumeName: volumeName,
                    volumePath: path,
                    filesDeleted: deletedFiles,
                    wasAutomatic: true
                )
                activityLogStore.logEvent(event)
            }

            if showNotifications, count > 0 {
                showNotification(title: "Katharsis", body: "Cleaned \(count) AppleDouble files from \(volumeName)")
            }
        }
    }

    private func showCleanPromptNotification(for volume: MountedVolume) {
        guard isBundledApp else {
            Log.app.info("\(volume.name) mounted. Clean metadata files? (Run as bundled app for interactive prompts)")
            return
        }

        let content = UNMutableNotificationContent()
        content.title = "Katharsis"
        content.body = "\(volume.name) mounted. Clean metadata files?"
        content.sound = .default
        content.categoryIdentifier = "CLEAN_PROMPT"
        content.userInfo = ["volumePath": volume.path, "volumeName": volume.name, "volumeUUID": volume.uuid ?? ""]

        let request = UNNotificationRequest(
            identifier: "clean-prompt-\(volume.path)",
            content: content,
            trigger: nil
        )

        UNUserNotificationCenter.current().add(request)
    }

    private func updateStats() {
        if let menu = statusItem.menu,
           let statsItem = menu.item(withTag: 100)
        {
            statsItem.title = "Cleaned: \(cleanedCount) files"
        }
    }

    private func showNotification(title: String, body: String) {
        guard isBundledApp else {
            Log.app.info("\(title): \(body)")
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
            if let error {
                Log.app.error("Notification error: \(error.localizedDescription)")
            }
        }
    }

    private func requestNotificationPermission() {
        guard isBundledApp else { return }

        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, error in
            if let error {
                Log.app.error("Notification permission error: \(error.localizedDescription)")
            }
        }
    }

    @objc private func cleanAllVolumes() {
        let volumes = VolumeWatcher.getMountedVolumes().filter(\.isExFATOrFAT32)
        let watchedPaths = Set(monitors.keys)
        // Capture settings before spawning task to avoid MainActor hop
        let moveToTrash = settingsStore.moveToTrash
        let logDetailedActivity = settingsStore.logDetailedActivity
        let showNotifications = settingsStore.showNotifications
        Task.detached(priority: .userInitiated) { [weak self] in
            for volume in volumes where watchedPaths.contains(volume.path) {
                await self?.cleanVolumeInBackground(
                    volume,
                    moveToTrash: moveToTrash,
                    logDetailedActivity: logDetailedActivity,
                    showNotifications: showNotifications
                )
            }
        }
    }

    @objc private func configureGit() {
        let result = GitConfigurator.configure()
        showNotification(title: "Katharsis", body: result ? "Git configured successfully" : "Git configuration failed")
    }

    @objc private func configureVSCode() {
        let result = VSCodeConfigurator.configure()
        showNotification(
            title: "Katharsis",
            body: result ? "VS Code configured successfully" : "VS Code configuration failed"
        )
    }

    // MARK: - Full Disk Access

    private func fdaStatusText() -> String {
        guard let status = cachedFDAStatus else {
            return "Full Disk Access: ..."
        }
        switch status {
        case .granted:
            return "Full Disk Access: ✓"
        case .denied:
            return "Full Disk Access: ✗ (Limited)"
        case .unknown:
            return "Full Disk Access: ?"
        }
    }

    /// Refreshes FDA status asynchronously and updates the menu
    private func refreshFDAStatusAsync() {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let status = PermissionChecker.fullDiskAccessStatus()
            DispatchQueue.main.async {
                self?.cachedFDAStatus = status
                self?.updateFDAStatusInMenu()
            }
        }
    }

    @objc private func openFDASettings() {
        PermissionChecker.openFullDiskAccessSettings()
        // Clear cache and refresh after a delay (give user time to grant access)
        PermissionChecker.clearCache()
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
            self?.refreshFDAStatusAsync()
        }
    }

    private func checkAndPromptForFDA() {
        guard !hasShownFDAPrompt else { return }

        // Use cached status if available, otherwise check async
        if let status = cachedFDAStatus {
            if status != .granted {
                hasShownFDAPrompt = true
                showFDANotification()
            }
        } else {
            // Check async and then prompt if needed
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                let status = PermissionChecker.fullDiskAccessStatus()
                DispatchQueue.main.async {
                    self?.cachedFDAStatus = status
                    self?.updateFDAStatusInMenu()
                    if status != .granted, !(self?.hasShownFDAPrompt ?? true) {
                        self?.hasShownFDAPrompt = true
                        self?.showFDANotification()
                    }
                }
            }
        }
    }

    private func showFDANotification() {
        guard isBundledApp else {
            Log.permissions.notice("Permission Needed: Grant Full Disk Access to clean all metadata files.")
            return
        }

        let content = UNMutableNotificationContent()
        content.title = "Katharsis - Permission Needed"
        content.body = "Grant Full Disk Access to clean all metadata files. Click to open Settings."
        content.sound = .default
        content.categoryIdentifier = "FDA_PROMPT"

        let request = UNNotificationRequest(
            identifier: "fda-prompt",
            content: content,
            trigger: nil
        )

        UNUserNotificationCenter.current().add(request)
    }

    private func updateFDAStatusInMenu() {
        guard let menu = statusItem.menu else { return }

        // Update status text
        if let fdaItem = menu.item(withTag: 102) {
            fdaItem.title = fdaStatusText()
        }

        // Show/hide grant FDA button based on status
        let needsFDA = cachedFDAStatus != .granted
        if let grantItem = menu.item(withTag: 103) {
            grantItem.isHidden = !needsFDA
        }
        if let separator = menu.item(withTag: 104) {
            separator.isHidden = !needsFDA
        }
    }

    @objc private func openPreferences() {
        // Reuse existing window if visible
        if let window = settingsWindow, window.isVisible {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        // Create settings window manually (works for both bundled and unbundled)
        let settingsView = SettingsView()
        let hostingController = NSHostingController(rootView: settingsView)

        let window = NSWindow(contentViewController: hostingController)
        window.title = "Katharsis Settings"
        window.styleMask = [.titled, .closable, .resizable, .miniaturizable]
        window.setContentSize(NSSize(width: 700, height: 500))
        window.center()
        window.makeKeyAndOrderFront(nil)

        settingsWindow = window
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    // MARK: - Git Repository Fix

    @objc private func fixGitRepository() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.message = "Select a git repository to fix"
        panel.prompt = "Fix Repository"

        if panel.runModal() == .OK, let url = panel.url {
            fixGitRepositoryAtPath(url.path)
        }
    }

    @objc private func scanWorkspace() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.message = "Select a workspace to scan for corrupted git repositories"
        panel.prompt = "Scan Workspace"

        if panel.runModal() == .OK, let url = panel.url {
            scanWorkspaceAtPath(url.path)
        }
    }

    private func fixGitRepositoryAtPath(_ path: String) {
        let repoName = URL(fileURLWithPath: path).lastPathComponent
        let moveToTrash = settingsStore.moveToTrash

        // Run in background to avoid blocking UI
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = GitRepoCleaner.fix(
                repoPath: path,
                dryRun: false,
                moveToTrash: moveToTrash
            )

            DispatchQueue.main.async {
                self?.handleFixResult(result, repoName: repoName)
            }
        }
    }

    private func scanWorkspaceAtPath(_ path: String) {
        let workspaceName = URL(fileURLWithPath: path).lastPathComponent

        // Run in background
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let results = GitRepoCleaner.scanWorkspace(at: path, maxDepth: 5)

            DispatchQueue.main.async {
                if results.isEmpty {
                    self?.showNotification(
                        title: "Katharsis",
                        body: "No corrupted git repositories found in \(workspaceName)"
                    )
                } else {
                    // Ask user if they want to fix all
                    self?.promptToFixAll(results: results, workspaceName: workspaceName)
                }
            }
        }
    }

    private func promptToFixAll(results: [GitRepoCleanResult], workspaceName: String) {
        let alert = NSAlert()
        alert.messageText = "Found Corrupted Repositories"
        alert.informativeText = "Found \(results.count) git repository(ies) with AppleDouble corruption in \(workspaceName).\n\nDo you want to fix all of them?"
        alert.alertStyle = .informational
        alert.addButton(withTitle: "Fix All")
        alert.addButton(withTitle: "Cancel")

        if alert.runModal() == .alertFirstButtonReturn {
            for result in results {
                fixGitRepositoryAtPath(result.repoPath)
            }
        }
    }

    private func handleFixResult(_ result: GitRepoCleanResult, repoName: String) {
        if let error = result.error {
            showNotification(title: "Katharsis - Error", body: "\(repoName): \(error)")
            return
        }

        if result.filesFound.isEmpty {
            showNotification(title: "Katharsis", body: "\(repoName): No corruption found")
            return
        }

        fixedReposCount += 1
        updateRepoStats()

        let verificationStatus = result.verification?.passed == true ? "verified OK" : "needs manual check"
        showNotification(
            title: "Katharsis - Fixed",
            body: "\(repoName): Cleaned \(result.filesCleaned) file(s), \(verificationStatus)"
        )
    }

    private func updateRepoStats() {
        if let menu = statusItem.menu,
           let repoStatsItem = menu.item(withTag: 101)
        {
            repoStatsItem.title = "Fixed repos: \(fixedReposCount)"
        }
    }
}

// MARK: - NSWindowDelegate for Drag & Drop

extension StatusBarController: NSWindowDelegate {
    func window(_: NSWindow, shouldDragDocumentWith _: NSEvent, from _: NSPoint, with _: NSPasteboard) -> Bool {
        true
    }
}

// MARK: - Drag Destination View

/// Custom view to handle drag & drop on the status bar button.
@MainActor
class DragDestinationView: NSView {
    private let onDrop: ([URL]) -> Void

    init(frame: NSRect, onDrop: @escaping ([URL]) -> Void) {
        self.onDrop = onDrop
        super.init(frame: frame)
        registerForDraggedTypes([.fileURL])
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        // Check if we have file URLs
        if let types = sender.draggingPasteboard.types, types.contains(.fileURL) {
            return .copy
        }
        return []
    }

    override func draggingUpdated(_: NSDraggingInfo) -> NSDragOperation {
        .copy
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: nil) as? [URL] else {
            return false
        }

        // Filter for directories only
        let directoryURLs = urls.filter { url in
            var isDirectory: ObjCBool = false
            return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) && isDirectory.boolValue
        }

        if !directoryURLs.isEmpty {
            onDrop(directoryURLs)
            return true
        }

        return false
    }
}
