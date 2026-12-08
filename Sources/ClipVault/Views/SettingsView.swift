import SwiftUI
import AppKit

struct SettingsView: View {
    @ObservedObject var model: AppModel
    @State private var showClearDialog = false

    var body: some View {
        Form {
            Section("General") {
                Picker("History size", selection: $model.historyLimit) {
                    ForEach(AppModel.historyLimitOptions, id: \.self) { limit in
                        Text("\(limit) items").tag(limit)
                    }
                }
                Text("Pinned items are always kept and don't count toward this limit.")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)

                Picker("Global shortcut", selection: $model.shortcut) {
                    ForEach(ShortcutPreset.all) { preset in
                        Text(preset.display).tag(preset)
                    }
                }

                Toggle(
                    "Launch at login",
                    isOn: Binding(
                        get: { model.launchAtLogin },
                        set: { model.setLaunchAtLogin($0) }
                    )
                )

                if let error = model.loginItemError {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
                if let error = model.shortcutError {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }

            Section("Paste Behavior") {
                Toggle("Paste automatically after choosing an item", isOn: $model.autoPaste)
                Text("Turn this off to only copy the item to the clipboard. Automatic pasting requires Accessibility permission.")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)

                HStack(spacing: 8) {
                    Image(systemName: model.accessibilityGranted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(model.accessibilityGranted ? Color.green : Color.orange)
                    Text(model.accessibilityGranted ? "Accessibility access granted" : "Accessibility access needed for auto-paste")
                        .font(.caption)
                    Spacer()
                    if !model.accessibilityGranted {
                        Button("Request Access") {
                            model.requestAccessibilityPermission()
                        }
                        .controlSize(.small)
                    }
                }

                if !model.accessibilityGranted {
                    Button("Open System Settings…") {
                        model.openAccessibilitySettings()
                    }
                    .font(.caption)
                }
            }

            Section("Privacy") {
                Toggle("Pause clipboard history", isOn: $model.isPaused)
                Toggle("Clear all history when quitting", isOn: $model.clearOnQuit)
                Text("ClipVault keeps history only on this Mac. Content marked confidential or transient by apps such as password managers is ignored automatically.")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                Text("History is stored unencrypted and excluded from backups. Enable FileVault for full-disk encryption.")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }

            Section("Storage") {
                HStack(spacing: 8) {
                    Text(model.store.directoryURL.path)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Button("Reveal") {
                        NSWorkspace.shared.activateFileViewerSelecting([model.store.directoryURL])
                    }
                    .controlSize(.small)
                }

                Button("Clear History…", role: .destructive) {
                    showClearDialog = true
                }
                .controlSize(.small)

                Text("Pinned items are kept unless you choose Clear Everything.")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }

            Section {
                HStack {
                    Text("ClipVault \(version)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("History stays local to this Mac.")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 540, height: 620)
        .confirmationDialog(
            "Clear Clipboard History",
            isPresented: $showClearDialog,
            titleVisibility: .visible
        ) {
            Button("Clear Unpinned", role: .destructive) {
                model.clearHistory(keepingPinned: true)
            }
            Button("Clear Everything", role: .destructive) {
                model.clearHistory(keepingPinned: false)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Pinned items are kept unless you clear everything.")
        }
        .onAppear {
            model.refreshAccessibility()
            model.refreshLaunchAtLogin()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.refreshAccessibility()
        }
    }

    private var version: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    }
}
