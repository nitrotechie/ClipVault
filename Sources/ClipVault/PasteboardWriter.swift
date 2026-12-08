import AppKit
import ClipVaultCore

/// Writes a history item back to the pasteboard, preserving rich/typed content where possible.
enum PasteboardWriter {
    @discardableResult
    static func write(_ item: ClipItem, plainText: Bool, store: HistoryStore) -> Bool {
        let pasteboard = NSPasteboard.general
        guard let objects = prepareObjects(for: item, plainText: plainText, store: store) else {
            return false
        }

        let previousItems = pasteboard.pasteboardItems
        pasteboard.clearContents()
        let wrote = pasteboard.writeObjects(objects)
        if !wrote {
            // Best-effort restore so a failed write does not destroy the user's clipboard.
            pasteboard.clearContents()
            if let previousItems, !previousItems.isEmpty {
                _ = pasteboard.writeObjects(previousItems)
            }
            return false
        }
        return true
    }

    private static func prepareObjects(
        for item: ClipItem,
        plainText: Bool,
        store: HistoryStore
    ) -> [NSPasteboardWriting]? {
        switch item.kind {
        case .text:
            guard let text = nonEmpty(item.text ?? item.displayText) else { return nil }
            return [makeItem(string: text)]

        case .link:
            guard let text = nonEmpty(item.text ?? item.displayText) else { return nil }
            let pasteboardItem = NSPasteboardItem()
            pasteboardItem.setString(text, forType: .string)
            if let url = item.webURL {
                pasteboardItem.setString(url.absoluteString, forType: .URL)
            }
            return [pasteboardItem]

        case .richText:
            if plainText {
                guard let text = nonEmpty(item.text ?? item.displayText) else { return nil }
                return [makeItem(string: text)]
            }
            let pasteboardItem = NSPasteboardItem()
            if let text = nonEmpty(item.text ?? item.displayText) {
                pasteboardItem.setString(text, forType: .string)
            }
            if let rtf = item.rtfData {
                pasteboardItem.setData(rtf, forType: .rtf)
            }
            if let html = item.html {
                pasteboardItem.setString(html, forType: .html)
            }
            guard pasteboardItem.types.contains(.string)
                || pasteboardItem.types.contains(.rtf)
                || pasteboardItem.types.contains(.html) else { return nil }
            return [pasteboardItem]

        case .image:
            guard let url = store.imageURL(for: item),
                  let data = try? Data(contentsOf: url),
                  let image = NSImage(data: data) else { return nil }
            let pasteboardItem = NSPasteboardItem()
            pasteboardItem.setData(data, forType: .png)
            if let tiff = image.tiffRepresentation {
                pasteboardItem.setData(tiff, forType: .tiff)
            }
            return [pasteboardItem]

        case .files:
            guard let paths = item.fileURLStrings, !paths.isEmpty else { return nil }
            if plainText {
                guard let text = nonEmpty(item.text ?? item.displayText) else { return nil }
                return [makeItem(string: text)]
            }
            return paths.map { URL(fileURLWithPath: $0) as NSURL }

        case .color:
            guard let hex = item.colorHex, let color = NSColor(hexString: hex) else { return nil }
            if plainText {
                return [makeItem(string: hex)]
            }
            return [color]
        }
    }

    private static func makeItem(string: String) -> NSPasteboardItem {
        let item = NSPasteboardItem()
        item.setString(string, forType: .string)
        return item
    }

    private static func nonEmpty(_ string: String) -> String? {
        string.isEmpty ? nil : string
    }
}
