import AppKit
import ApplicationServices
import Combine
import ServiceManagement
import ClipVaultCore

/// Central UI + settings state for the clipboard panel.
final class AppModel: ObservableObject {
    static let historyLimitOptions = [25, 50, 100, 250, 500, 1000]

    let store: HistoryStore
    let monitor: ClipboardMonitor

    @Published var searchText = ""
    @Published var filter: ClipFilter = .all
    @Published var selectedID: UUID?
    @Published var sessionToken = UUID()

    @Published var isPaused: Bool {
        didSet {
            monitor.isPaused = isPaused
            defaults.set(isPaused, forKey: Keys.paused)
        }
    }

    @Published var historyLimit: Int {
        didSet {
            defaults.set(historyLimit, forKey: Keys.limit)
            store.limit = historyLimit
        }
    }

    @Published var autoPaste: Bool {
        didSet { defaults.set(autoPaste, forKey: Keys.autoPaste) }
    }

    @Published var clearOnQuit: Bool {
        didSet { defaults.set(clearOnQuit, forKey: Keys.clearOnQuit) }
    }

    @Published var shortcut: ShortcutPreset {
        didSet { defaults.set(shortcut.id, forKey: Keys.shortcutID) }
    }

    @Published var launchAtLogin = false
    @Published var loginItemError: String?
    @Published var shortcutError: String?
    @Published var accessibilityGranted = AXIsProcessTrusted()
    @Published var isFirstLaunch = false

    private let defaults = UserDefaults.standard
    private var cancellables = Set<AnyCancellable>()

    init(store: HistoryStore, monitor: ClipboardMonitor) {
        self.store = store
        self.monitor = monitor

        let savedLimit = defaults.integer(forKey: Keys.limit)
        historyLimit = Self.historyLimitOptions.contains(savedLimit) ? savedLimit : 100
        autoPaste = defaults.object(forKey: Keys.autoPaste) as? Bool ?? true
        clearOnQuit = defaults.object(forKey: Keys.clearOnQuit) as? Bool ?? false
        isPaused = defaults.object(forKey: Keys.paused) as? Bool ?? false
        if let savedShortcutID = defaults.string(forKey: Keys.shortcutID),
           let savedShortcut = ShortcutPreset.all.first(where: { $0.id == savedShortcutID }) {
            shortcut = savedShortcut
        } else {
            shortcut = ShortcutPreset.default
        }

        isFirstLaunch = !defaults.bool(forKey: Keys.hasLaunchedBefore)
        defaults.set(true, forKey: Keys.hasLaunchedBefore)

        store.limit = historyLimit
        monitor.isPaused = isPaused
        refreshAccessibility()
        refreshLaunchAtLogin()

        store.$items
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.objectWillChange.send()
                self.ensureSelection()
            }
            .store(in: &cancellables)
    }

    // MARK: - Derived history lists

    var filteredItems: [ClipItem] {
        store.items.filter { $0.matches(searchText: searchText, filter: filter) }
    }

    var pinnedItems: [ClipItem] {
        filteredItems.filter(\.isPinned)
    }

    var recentItems: [ClipItem] {
        filteredItems.filter { !$0.isPinned }
    }

    /// Flattened list in on-screen order, used for keyboard navigation.
    var visibleItems: [ClipItem] {
        pinnedItems + recentItems
    }

    var selectedItem: ClipItem? {
        guard let selectedID else { return visibleItems.first }
        return visibleItems.first(where: { $0.id == selectedID }) ?? visibleItems.first
    }

    // MARK: - Session / selection

    func beginSession() {
        refreshAccessibility()
        searchText = ""
        filter = .all
        sessionToken = UUID()
        // Select the most recent unpinned item; fall back to pinned items.
        selectedID = recentItems.first?.id ?? pinnedItems.first?.id
    }

    func ensureSelection() {
        let visible = visibleItems
        guard !visible.isEmpty else {
            if selectedID != nil { selectedID = nil }
            return
        }
        if let selectedID, visible.contains(where: { $0.id == selectedID }) { return }
        selectedID = visible.first?.id
    }

    func moveSelection(_ delta: Int) {
        let visible = visibleItems
        guard !visible.isEmpty else {
            selectedID = nil
            return
        }
        let currentIndex = visible.firstIndex(where: { $0.id == selectedID }) ?? 0
        let nextIndex = (currentIndex + delta + visible.count) % visible.count
        selectedID = visible[nextIndex].id
    }

    func delete(_ item: ClipItem) {
        let visibleBefore = visibleItems
        let oldIndex = visibleBefore.firstIndex(where: { $0.id == item.id }) ?? 0
        store.delete(item)
        let after = visibleItems
        if after.isEmpty {
            selectedID = nil
        } else {
            selectedID = after[min(oldIndex, after.count - 1)].id
        }
    }

    func togglePin(_ item: ClipItem) {
        store.setPinned(!item.isPinned, for: item)
        ensureSelection()
    }

    func clearHistory(keepingPinned: Bool) {
        store.clear(keepingPinned: keepingPinned)
        selectedID = nil
        ensureSelection()
    }

    // MARK: - Settings

    func setLaunchAtLogin(_ enabled: Bool) {
        guard Bundle.main.bundleURL.pathExtension == "app" else {
            loginItemError = "Launch at login is available when running ClipVault.app."
            return
        }
        do {
            if enabled {
                if SMAppService.mainApp.status != .enabled {
                    try SMAppService.mainApp.register()
                }
            } else {
                if SMAppService.mainApp.status == .enabled {
                    try SMAppService.mainApp.unregister()
                }
            }
            launchAtLogin = enabled
            loginItemError = nil
        } catch {
            loginItemError = error.localizedDescription
            refreshLaunchAtLogin()
        }
    }

    func refreshLaunchAtLogin() {
        guard Bundle.main.bundleURL.pathExtension == "app" else {
            launchAtLogin = false
            return
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    func refreshAccessibility() {
        let granted = AXIsProcessTrusted()
        if granted != accessibilityGranted {
            accessibilityGranted = granted
        }
    }

    func requestAccessibilityPermission() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        AXIsProcessTrustedWithOptions(options)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.refreshAccessibility()
        }
    }

    func openAccessibilitySettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else { return }
        NSWorkspace.shared.open(url)
    }

    // MARK: - Keys

    private enum Keys {
        static let limit = "historyLimit"
        static let autoPaste = "autoPaste"
        static let clearOnQuit = "clearOnQuit"
        static let paused = "historyPaused"
        static let shortcutID = "shortcutID"
        static let hasLaunchedBefore = "hasLaunchedBefore"
    }
}
