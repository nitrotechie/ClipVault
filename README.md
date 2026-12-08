# ClipVault

A native macOS clipboard manager that brings the Windows `Win+V` clipboard experience to the Mac.

ClipVault lives in your menu bar, remembers what you copy, and lets you search, pin,
and paste anything back into the app you were using. It is written in Swift and
SwiftUI, so it is fast and light. Everything stays on your Mac.

[Security policy](SECURITY.md) · [Privacy policy](PRIVACY.md) · [MIT License](LICENSE)

<img src="docs/screenshot.png" width="420" alt="ClipVault clipboard history panel">


---

## Features

- **Clipboard history** — text, rich text, links, images, files, and colors
- **Global shortcut** — press `⇧⌘V` anywhere to open the panel
- **Search** — filter by text or app name as you type
- **Filters** — All, Text, Links, Images, Files, Pinned
- **Pins** — keep important items forever; pinned items don't count toward the limit
- **Auto-paste** — choose an item and it is pasted into the app you were using
- **Paste as plain text** — strip formatting with `⌘↩` or the context menu
- **Keyboard-first** — arrow keys, Return, Delete, Escape
- **Delete / clear** — remove individual items, clear unpinned, or clear everything
- **Pause** — temporarily stop recording new copies
- **Persistent history** — survives restarts; configurable size (25–1000 items)
- **Privacy-aware** — ignores clipboard content marked confidential/transient by apps
  such as password managers, skips Universal Clipboard, excludes its panel from screen
  capture, and can clear all history on quit; everything stays on this Mac
- **Launch at login** — optional
- **Image previews, source app, relative timestamps**

### Windows clipboard parity

| Windows (`Win+V`) | ClipVault |
| --- | --- |
| Clipboard history | Yes |
| Pin items | Yes |
| Search | Yes |
| Delete individual items | Yes |
| Clear all / preserve pins | Yes |
| Paste as plain text | Yes (`⌘↩`) |
| Text / HTML / images / file lists | Yes |
| Sync across devices | Intentionally local-only |
| Emoji / GIF picker | Use the system emoji picker (`⌃⌘Space`); GIFs are stored as images |
| History size 25 items | Configurable 25–1000 (default 100) |

Sync was left out by design so history never leaves this Mac. It can be added later
with CloudKit if you want it.

---

## Requirements

- macOS 14 (Sonoma) or later
- Xcode 16+ / Swift 6.0+ to build
- Accessibility permission for automatic pasting (optional but recommended)

---

## Install

Download the latest universal build (`arm64` + `x86_64`) from
[Releases](https://github.com/nitrotechie/ClipVault/releases), unzip it, and move
`ClipVault.app` to `/Applications`.

The release is ad-hoc code-signed with the hardened runtime but is **not notarized**
(no Developer ID certificate is available for this project). On first launch macOS may
ask you to confirm; use **System Settings → Privacy & Security → Open Anyway** or
right-click the app and choose **Open**. You can verify the download with the
published SHA-256 checksum.

Only bypass Gatekeeper if you trust the source and have verified the checksum. If your
security policy requires notarized software, build from source instead of using the
prebuilt app.

Then press **`⇧⌘V`** anywhere. Clicking the clipboard icon in the menu bar also opens
the panel.

To build from source:

```bash
cd ClipVault
./Scripts/build_app.sh              # builds dist/ClipVault.app (native arch)
UNIVERSAL=1 ./Scripts/build_app.sh  # builds a universal app
./Scripts/build_app.sh --install    # builds and installs to /Applications
./Scripts/build_app.sh --release    # builds a universal release zip + checksum
```

The build script defaults to **ad-hoc signing**. If you have your own code-signing
identity (do not use an employer's certificate for a personal project), pass it
explicitly:

```bash
CODESIGN_IDENTITY="Apple Development: Your Name (TEAMID)" ./Scripts/build_app.sh
```

The script signs with the hardened runtime and verifies the signature.

### First launch

1. Open ClipVault (menu bar icon appears).
2. Press `⇧⌘V`, or click the icon, to open the panel.
3. To enable auto-paste, allow ClipVault under
   **System Settings → Privacy & Security → Accessibility**.
   Without this permission ClipVault still copies your selection to the clipboard;
   you just press `⌘V` yourself.

---

## Using ClipVault

| Action | Shortcut |
| --- | --- |
| Open / close panel | `⇧⌘V` (configurable) |
| Move selection | `↑` / `↓` |
| Paste selected item | `Return` |
| Paste as plain text | `⌘Return` |
| Pin / unpin selected | `⌘P` |
| Delete selected | `⌘⌫` |
| Close panel | `Esc` |
| Clear history | Trash button in panel header |

Clicking any row pastes it. Right-click a row for Paste, Paste as Plain Text,
Open Link / Show in Finder, Pin, and Delete.

The panel header has search, type filters, pause/resume, and clear. The footer shows
the active shortcuts and the number of stored items.

### Change the global shortcut

Open **Settings…** from the gear in the panel footer or the menu bar menu, then pick
`⇧⌘V`, `⌥⌘V`, `⌃⌥V`, or `⇧⌘C`.

> **Note:** `⇧⌘V` is “Paste and Match Style” in some apps (Chrome, TextEdit, etc.).
> ClipVault's global shortcut takes precedence while it is running. Choose `⌥⌘V` if
> you use paste-and-match-style often.

### Settings

- History size (25 / 50 / 100 / 250 / 500 / 1000)
- Global shortcut
- Launch at login
- Automatic paste on/off
- Accessibility status and shortcuts to grant it
- Pause history
- Clear all history when quitting
- Reveal storage folder
- Clear history (keep pins or clear everything)

---

## Storage & privacy

- History: `~/Library/Application Support/ClipVault/`
  - `history.json` — item metadata, text, rich text, thumbnails
  - `images/` — full-resolution PNGs for image clips
- The folder is restricted to your user (`0700`) and files to `0600`, and is marked
  as excluded from backups. See [PRIVACY.md](PRIVACY.md) for details.
- No network calls, accounts, analytics, or telemetry. The app links only Apple
  frameworks; there are no third-party dependencies.
- History is stored **unencrypted** on disk. FileVault is recommended. Use Pause or
  clear history if you copy sensitive material.
- Clipboard content marked with `org.nspasteboard.ConcealedType`,
  `org.nspasteboard.TransientType`, or `org.nspasteboard.AutoGeneratedType` is ignored,
  which covers common password managers.
- Known password-manager bundle IDs are also skipped, and Universal Clipboard content
  from other devices is not persisted (history is local-only). This is best-effort: if
  an app does not mark sensitive content, pause history before copying.
- The panel is excluded from screen capture and hidden on screen lock/sleep.
- **Clear all history when quitting** is available in Settings for additional privacy.
- Clipboard text larger than 4 MB is skipped (similar to Windows' clipboard limit).- Rich-text payloads larger than 16 MB are reduced to plain text. RTF and HTML are
  stored verbatim but are never parsed by ClipVault.
- Images larger than 32 MB or 60 megapixels are skipped to avoid decompression bombs.

### Uninstall

1. Quit ClipVault from the menu bar.
2. Remove it from **System Settings → Privacy & Security → Accessibility**.
3. Delete `/Applications/ClipVault.app` and
   `~/Library/Application Support/ClipVault/`.
4. Remove the login item in **System Settings → General → Login Items** if enabled.

---

## Development

```bash
swift build          # debug build
swift test           # core unit tests
swift run            # run the bare executable (menu bar app)
```

For normal use, build the `.app` bundle — Accessibility permission and launch-at-login
work reliably only for a bundled app. Open `Package.swift` directly in Xcode if you
prefer the IDE.

### Project layout

```
ClipVault/
├── Package.swift
├── LICENSE
├── SECURITY.md
├── PRIVACY.md
├── Resources/
│   ├── Info.plist
│   └── AppIcon.icns
├── Scripts/
│   ├── build_app.sh
│   └── generate_icon.swift
├── Sources/
│   ├── ClipVaultCore/          # models + persistent history (unit-tested)
│   │   ├── ClipItem.swift
│   │   └── HistoryStore.swift
│   └── ClipVault/              # AppKit + SwiftUI app
│       ├── main.swift
│       ├── AppDelegate.swift
│       ├── AppModel.swift
│       ├── PanelController.swift
│       ├── ClipboardMonitor.swift
│       ├── PasteboardWriter.swift
│       ├── HotKeyManager.swift
│       ├── SettingsWindowController.swift
│       ├── Extensions.swift
│       └── Views/
│           ├── HistoryPanelView.swift
│           ├── ClipRowView.swift
│           ├── SettingsView.swift
│           └── PanelBackground.swift
├── Tests/
│   └── ClipVaultCoreTests/
└── docs/
    └── releases/
```

### How it works

- **Monitoring** — polls `NSPasteboard.general.changeCount` every 0.4 s, captures the
  richest available representation, deduplicates, and persists.
- **Panel** — a borderless floating `NSPanel` hosting SwiftUI content; activates,
  focuses the search field, and restores focus to the previous app when closed.
- **Auto-paste** — writes the chosen item back to the pasteboard, re-activates the
  previous app, then posts `⌘V` with `CGEvent` (requires Accessibility).
- **Global hotkey** — Carbon `RegisterEventHotKey` (no Accessibility permission needed).
- **Persistence** — JSON index plus PNG files, debounced atomic saves.
- **Ignoring our own writes** — after pasting, the monitor acknowledges the new
  pasteboard change count so it doesn't re-record the item.

### Development flags

```bash
# Show the panel at launch
./dist/ClipVault.app/Contents/MacOS/ClipVault --show-panel

# Print Accessibility trust status and exit
./dist/ClipVault.app/Contents/MacOS/ClipVault --accessibility-status

# Debug builds only: render the panel to a PNG (not compiled into release builds)
swift build
.build/debug/ClipVault --show-panel \
  --screenshot=/tmp/panel.png --screenshot-delay=2
```

`--screenshot` is compiled out of release builds with `#if DEBUG`, so the shipped app
cannot dump your clipboard panel to a file.

### Security

See [SECURITY.md](SECURITY.md) for the threat model, security design, and reporting
instructions. Summary:

- Local-only; no networking code, telemetry, or third-party dependencies.
- The app itself makes no network requests. Choosing **Open Link** hands an `http`/
  `https` URL to your default browser.
- Only requests Accessibility, used solely to post the final `⌘V` keystroke. It does
  not read other apps' contents through the Accessibility API.
- Clipboard content is never written to logs in release builds.
- Storage is user-only, excluded from backups, and images are size/decoded-dimension
  checked. Image file references are sanitized against path traversal.
- The panel is excluded from screen capture, and link opening is limited to
  `http`/`https`.
- Universal Clipboard content is ignored by default, and common password-manager
  content types/bundle IDs are skipped.
- Release builds use the hardened runtime and are ad-hoc code-signed.

### Notes / limitations

- The app is not notarized. Release builds are ad-hoc signed with the hardened runtime;
  public notarized distribution would require a Developer ID certificate.
- Accessibility permission is tied to the code signature. Rebuilding with a different
  signing identity may require re-granting permission.
- The app is not sandboxed and is distributed outside the Mac App Store; auto-paste
  uses Accessibility keystroke injection. Review the source before granting that
  permission.
- History is not encrypted at rest; enable FileVault and use Pause/Clear for sensitive
  contents.
- Animated GIFs are stored as still images.
- Cross-device sync is not implemented (by choice).
