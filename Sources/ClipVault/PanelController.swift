import AppKit
import ApplicationServices
import Carbon.HIToolbox
import SwiftUI
import ClipVaultCore

final class ClipboardPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Owns the floating clipboard panel, keyboard focus, and auto-paste behavior.
final class PanelController {
    private let model: AppModel
    private let monitor: ClipboardMonitor
    private let onOpenSettings: () -> Void
    private let panel: ClipboardPanel
    private var hostingView: NSHostingView<HistoryPanelView>?
    private var lastExternalApp: NSRunningApplication?
    private var didPromptAccessibility = false
    private var workspaceObserver: NSObjectProtocol?
    private var resignObserver: NSObjectProtocol?
    private var sleepObserver: NSObjectProtocol?
    private var lockObservers: [NSObjectProtocol] = []

    var isVisible: Bool { panel.isVisible }
    var isKey: Bool { panel.isKeyWindow }

    init(model: AppModel, monitor: ClipboardMonitor, onOpenSettings: @escaping () -> Void) {
        self.model = model
        self.monitor = monitor
        self.onOpenSettings = onOpenSettings

        let panel = ClipboardPanel(
            contentRect: NSRect(x: 0, y: 0, width: PanelLayout.width, height: PanelLayout.height),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.sharingType = .none
        panel.isMovableByWindowBackground = true
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = false
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .utilityWindow
        self.panel = panel

        workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self,
                  let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            if app.processIdentifier != ProcessInfo.processInfo.processIdentifier {
                self.lastExternalApp = app
            }
        }

        resignObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self, self.panel.isVisible else { return }
            self.hide(restoreFocus: false)
        }

        sleepObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.screensDidSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.hide(restoreFocus: false)
        }

        for name in ["com.apple.screenIsLocked", "com.apple.screensaver.didstart"] {
            let token = DistributedNotificationCenter.default().addObserver(
                forName: Notification.Name(name),
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.hide(restoreFocus: false)
            }
            lockObservers.append(token)
        }
    }

    deinit {
        if let workspaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(workspaceObserver)
        }
        if let resignObserver {
            NotificationCenter.default.removeObserver(resignObserver)
        }
        if let sleepObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(sleepObserver)
        }
        for observer in lockObservers {
            DistributedNotificationCenter.default().removeObserver(observer)
        }
    }

    // MARK: - Showing & hiding

    func toggle() {
        if panel.isVisible {
            hide()
        } else {
            show()
        }
    }

    func show() {
        ensureContent()

        let frontmost = NSWorkspace.shared.frontmostApplication
        if let frontmost,
           frontmost.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            lastExternalApp = frontmost
        }

        model.beginSession()
        positionPanel()

        NSApp.activate()
        panel.alphaValue = 0
        panel.makeKeyAndOrderFront(nil)
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.model.sessionToken = UUID()
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.12
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1
        }
    }

    func hide(restoreFocus: Bool = true) {
        guard panel.isVisible else { return }
        panel.orderOut(nil)
        if restoreFocus,
           let lastExternalApp,
           !lastExternalApp.isTerminated,
           lastExternalApp.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            lastExternalApp.activate()
        }
    }

    // MARK: - Pasting

    func paste(_ item: ClipItem, plainText: Bool) {
        #if DEBUG
        NSLog("ClipVault: paste requested kind=\(item.kind.rawValue) plainText=\(plainText)")
        #endif
        let wrote = PasteboardWriter.write(item, plainText: plainText, store: model.store)
        monitor.acknowledgeCurrentPasteboard()
        guard wrote else {
            NSLog("ClipVault: could not write to pasteboard")
            return
        }

        let target = lastExternalApp
        panel.orderOut(nil)

        guard model.autoPaste else {
            #if DEBUG
            NSLog("ClipVault: auto-paste disabled; copied only")
            #endif
            activateQuietly(target)
            return
        }

        let trusted = AXIsProcessTrusted()
        #if DEBUG
        NSLog("ClipVault: auto-paste trusted=\(trusted) target=\(target?.localizedName ?? "nil")")
        #endif
        guard trusted else {
            handleMissingAccessibility(target: target)
            return
        }

        activateQuietly(target)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            self?.sendPasteKeystroke(to: target)
        }
    }

    private func activateQuietly(_ app: NSRunningApplication?) {
        guard let app, !app.isTerminated,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return }
        app.activate()
    }

    private func sendPasteKeystroke(to target: NSRunningApplication?) {
        guard AXIsProcessTrusted() else {
            #if DEBUG
            NSLog("ClipVault: not posting Cmd+V — accessibility not granted")
            #endif
            return
        }
        guard !IsSecureEventInputEnabled() else {
            #if DEBUG
            NSLog("ClipVault: not posting Cmd+V — secure input is active")
            #endif
            return
        }
        guard let target else {
            #if DEBUG
            NSLog("ClipVault: not posting Cmd+V — no target app")
            #endif
            return
        }
        guard let frontmost = NSWorkspace.shared.frontmostApplication,
              frontmost.processIdentifier == target.processIdentifier else {
            #if DEBUG
            NSLog("ClipVault: not posting Cmd+V — target is not frontmost")
            #endif
            return
        }
        #if DEBUG
        NSLog("ClipVault: posting Cmd+V to \(target.localizedName ?? "?")")
        #endif

        let keyCode = CGKeyCode(9) // V
        guard let source = CGEventSource(stateID: .privateState) else { return }
        let keyDown = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true)
        keyDown?.flags = .maskCommand
        let keyUp = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false)
        keyUp?.flags = .maskCommand

        guard let keyDown, let keyUp else { return }
        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
    }

    private func handleMissingAccessibility(target: NSRunningApplication?) {
        activateQuietly(target)

        guard !didPromptAccessibility else { return }
        didPromptAccessibility = true
        model.refreshAccessibility()

        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = "Enable Auto-Paste"
        alert.informativeText = "The item is on your clipboard. To enable automatic pasting, allow ClipVault under System Settings › Privacy & Security › Accessibility.\n\nAfter dismissing this dialog, press ⌘V in the app where you want to paste this item."
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "Not Now")

        NSApp.activate()
        let response = alert.runModal()
        if response == .alertFirstButtonReturn {
            model.openAccessibilitySettings()
            model.requestAccessibilityPermission()
        } else {
            activateQuietly(target)
        }
        model.refreshAccessibility()
    }

    // MARK: - Panel content

    #if DEBUG
    /// Renders the panel content to a PNG. Debug-only UI verification helper.
    @discardableResult
    func captureContent(to url: URL) -> Bool {
        guard let view = panel.contentView,
              let representation = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return false }
        view.cacheDisplay(in: view.bounds, to: representation)
        guard let data = representation.representation(using: .png, properties: [:]) else { return false }
        do {
            try data.write(to: url, options: .atomic)
            return true
        } catch {
            NSLog("ClipVault: failed to write screenshot")
            return false
        }
    }
    #endif

    private func ensureContent() {
        guard hostingView == nil else { return }
        let root = HistoryPanelView(
            model: model,
            onPaste: { [weak self] item, plainText in
                self?.paste(item, plainText: plainText)
            },
            onClose: { [weak self] in
                self?.hide()
            },
            onOpenSettings: onOpenSettings
        )
        let hosting = NSHostingView(rootView: root)
        hosting.frame = NSRect(x: 0, y: 0, width: PanelLayout.width, height: PanelLayout.height)
        hosting.autoresizingMask = [.width, .height]
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = NSColor.clear.cgColor
        panel.contentView = hosting
        hostingView = hosting
    }

    private func positionPanel() {
        let mouseLocation = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { $0.frame.contains(mouseLocation) })
            ?? NSScreen.main
            ?? NSScreen.screens.first
        guard let screen else { return }

        let visible = screen.visibleFrame
        let width = PanelLayout.width
        let height = PanelLayout.height
        let topMargin = max(48, visible.height * 0.15)
        let x = visible.midX - width / 2
        let y = max(visible.minY + 16, visible.maxY - height - topMargin)
        panel.setFrame(NSRect(x: x, y: y, width: width, height: height), display: false)
    }
}
