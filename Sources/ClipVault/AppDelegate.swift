import AppKit
import Combine
import ClipVaultCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var model: AppModel!
    private var panelController: PanelController!
    private var settingsController: SettingsWindowController!
    private var hotKeyManager: HotKeyManager!
    private var statusItem: NSStatusItem!
    private var keyMonitor: Any?
    private var cancellables = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        if CommandLine.arguments.contains("--accessibility-status") {
            print("accessibility=\(AXIsProcessTrusted())")
            NSApp.terminate(nil)
            return
        }

        NSApp.setActivationPolicy(.accessory)
        setupMainMenu()

        let store = HistoryStore()
        let monitor = ClipboardMonitor()
        let model = AppModel(store: store, monitor: monitor)
        self.model = model

        monitor.onNewClip = { [weak self] candidate in
            self?.model.store.add(candidate)
        }
        monitor.start()

        panelController = PanelController(model: model, monitor: monitor) { [weak self] in
            self?.showSettings()
        }

        hotKeyManager = HotKeyManager()
        hotKeyManager.onPress = { [weak self] in
            self?.panelController.toggle()
        }
        registerHotKey(model.shortcut)
        model.$shortcut
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] preset in
                guard let self else { return }
                self.registerHotKey(preset)
                self.statusItem?.button?.toolTip = "ClipVault — \(preset.display)"
            }
            .store(in: &cancellables)

        settingsController = SettingsWindowController(model: model)
        setupStatusItem()
        setupKeyMonitor()

        if model.isFirstLaunch || CommandLine.arguments.contains("--show-panel") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                self?.panelController.show()
            }
        }

        #if DEBUG
        if let argument = CommandLine.arguments.first(where: { $0.hasPrefix("--screenshot=") }) {
            let path = String(argument.dropFirst("--screenshot=".count))
            let delayArgument = CommandLine.arguments.first(where: { $0.hasPrefix("--screenshot-delay=") })
            let delay = delayArgument.flatMap { Double($0.dropFirst("--screenshot-delay=".count)) } ?? 1.8
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                self?.panelController.captureContent(to: URL(fileURLWithPath: path))
                NSApp.terminate(nil)
            }
        }
        #endif
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let model, model.clearOnQuit {
            model.store.clear(keepingPinned: false)
        }
        model?.store.saveNow()
        hotKeyManager?.unregister()
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag, let panelController {
            panelController.show()
        }
        return true
    }

    // MARK: - Hotkey

    @discardableResult
    private func registerHotKey(_ preset: ShortcutPreset) -> Bool {
        let succeeded = hotKeyManager.register(preset)
        model.shortcutError = succeeded
            ? nil
            : "The shortcut \(preset.display) is already used by another app. Choose a different one."
        return succeeded
    }

    // MARK: - Status item

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        guard let button = statusItem.button else { return }
        let image = NSImage(systemSymbolName: "doc.on.clipboard", accessibilityDescription: "ClipVault")
        image?.isTemplate = true
        button.image = image
        button.toolTip = "ClipVault — \(model.shortcut.display)"
        button.target = self
        button.action = #selector(statusItemClicked(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        guard let event = NSApp.currentEvent else {
            panelController.toggle()
            return
        }
        if event.type == .rightMouseUp || event.modifierFlags.contains(.control) {
            showStatusMenu()
        } else {
            panelController.toggle()
        }
    }

    private func showStatusMenu() {
        let menu = NSMenu()

        let openItem = NSMenuItem(
            title: "Open ClipVault  \(model.shortcut.display)",
            action: #selector(openFromMenu),
            keyEquivalent: ""
        )
        openItem.target = self
        menu.addItem(openItem)

        menu.addItem(.separator())

        let pauseItem = NSMenuItem(
            title: model.isPaused ? "Resume History" : "Pause History",
            action: #selector(togglePauseFromMenu),
            keyEquivalent: ""
        )
        pauseItem.target = self
        pauseItem.state = model.isPaused ? .on : .off
        menu.addItem(pauseItem)

        let clearItem = NSMenuItem(
            title: "Clear History…",
            action: #selector(clearHistoryFromMenu),
            keyEquivalent: ""
        )
        clearItem.target = self
        menu.addItem(clearItem)

        menu.addItem(.separator())

        let settingsItem = NSMenuItem(
            title: "Settings…",
            action: #selector(openSettingsFromMenu),
            keyEquivalent: ","
        )
        settingsItem.target = self
        menu.addItem(settingsItem)

        let aboutItem = NSMenuItem(
            title: "About ClipVault",
            action: #selector(showAboutFromMenu),
            keyEquivalent: ""
        )
        aboutItem.target = self
        menu.addItem(aboutItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: "Quit ClipVault",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        )
        quitItem.target = NSApp
        menu.addItem(quitItem)

        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func openFromMenu() {
        panelController.show()
    }

    @objc private func togglePauseFromMenu() {
        model.isPaused.toggle()
    }

    @objc private func clearHistoryFromMenu() {
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = "Clear Clipboard History?"
        alert.informativeText = "Pinned items can be preserved, or you can clear everything."
        alert.addButton(withTitle: "Clear Unpinned")
        alert.addButton(withTitle: "Clear Everything")
        alert.addButton(withTitle: "Cancel")

        switch alert.runModal() {
        case .alertFirstButtonReturn:
            model.clearHistory(keepingPinned: true)
        case .alertSecondButtonReturn:
            model.clearHistory(keepingPinned: false)
        default:
            break
        }
    }

    @objc private func openSettingsFromMenu() {
        showSettings()
    }

    @objc private func showAboutFromMenu() {
        NSApp.activate()
        NSApp.orderFrontStandardAboutPanel(nil)
    }

    private func showSettings() {
        if panelController.isVisible {
            panelController.hide(restoreFocus: false)
        }
        settingsController.show()
    }

    // MARK: - Keyboard

    private func setupKeyMonitor() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.panelController.isVisible, self.panelController.isKey else {
                return event
            }
            return self.handleKeyEvent(event)
        }
    }

    private func handleKeyEvent(_ event: NSEvent) -> NSEvent? {
        let command = event.modifierFlags.contains(.command)
        switch event.keyCode {
        case 125: // Down
            model.moveSelection(1)
            return nil
        case 126: // Up
            model.moveSelection(-1)
            return nil
        case 53: // Escape
            panelController.hide()
            return nil
        case 36: // Return
            guard let item = model.selectedItem else { return nil }
            #if DEBUG
            NSLog("ClipVault: return pressed for \(item.kind.rawValue)")
            #endif
            panelController.paste(item, plainText: command)
            return nil
        case 51: // Delete
            guard command, let item = model.selectedItem else { return event }
            model.delete(item)
            return nil
        case 35: // P
            guard command, let item = model.selectedItem else { return event }
            model.togglePin(item)
            return nil
        case 13: // W
            guard command else { return event }
            panelController.hide()
            return nil
        default:
            return event
        }
    }

    // MARK: - Main menu (used while Settings is open)

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu(title: "ClipVault")
        appMenu.addItem(
            withTitle: "About ClipVault",
            action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
            keyEquivalent: ""
        )
        appMenu.addItem(.separator())
        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(openSettingsFromMenu), keyEquivalent: ",")
        settingsItem.target = self
        appMenu.addItem(settingsItem)
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide ClipVault", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(withTitle: "Hide Others", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        appMenu.items.last?.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(withTitle: "Quit ClipVault", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: NSSelectorFromString("undo:"), keyEquivalent: "z")
        editMenu.addItem(withTitle: "Redo", action: NSSelectorFromString("redo:"), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)
        NSApp.windowsMenu = windowMenu

        NSApp.mainMenu = mainMenu
    }
}
