import Carbon.HIToolbox
import Foundation

/// A user-selectable global shortcut.
struct ShortcutPreset: Identifiable, Hashable {
    let id: String
    let keyCode: UInt32
    let carbonModifiers: UInt32
    let display: String

    static let all: [ShortcutPreset] = [
        ShortcutPreset(
            id: "shiftCommandV",
            keyCode: UInt32(kVK_ANSI_V),
            carbonModifiers: UInt32(cmdKey | shiftKey),
            display: "⇧⌘V"
        ),
        ShortcutPreset(
            id: "optionCommandV",
            keyCode: UInt32(kVK_ANSI_V),
            carbonModifiers: UInt32(cmdKey | optionKey),
            display: "⌥⌘V"
        ),
        ShortcutPreset(
            id: "controlOptionV",
            keyCode: UInt32(kVK_ANSI_V),
            carbonModifiers: UInt32(controlKey | optionKey),
            display: "⌃⌥V"
        ),
        ShortcutPreset(
            id: "shiftCommandC",
            keyCode: UInt32(kVK_ANSI_C),
            carbonModifiers: UInt32(cmdKey | shiftKey),
            display: "⇧⌘C"
        ),
    ]

    static var `default`: ShortcutPreset { all[0] }
}

/// Registers a system-wide hotkey through Carbon, which does not need Accessibility permission.
final class HotKeyManager {
    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?
    var onPress: (() -> Void)?

    @discardableResult
    func register(_ preset: ShortcutPreset) -> Bool {
        unregister()

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let userData = Unmanaged.passUnretained(self).toOpaque()
        let installStatus = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, userData in
                guard let event, let userData else { return OSStatus(eventNotHandledErr) }
                var hotKeyID = EventHotKeyID()
                let status = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                guard status == noErr else { return status }
                let manager = Unmanaged<HotKeyManager>.fromOpaque(userData).takeUnretainedValue()
                DispatchQueue.main.async {
                    manager.onPress?()
                }
                return noErr
            },
            1,
            &eventType,
            userData,
            &eventHandlerRef
        )
        guard installStatus == noErr else { return false }

        let hotKeyID = EventHotKeyID(signature: OSType(0x434C5654), id: 1) // 'CVLT'
        let registerStatus = RegisterEventHotKey(
            preset.keyCode,
            preset.carbonModifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
        guard registerStatus == noErr else {
            unregister()
            return false
        }
        return true
    }

    func unregister() {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
            self.eventHandlerRef = nil
        }
    }

    deinit {
        unregister()
    }
}
