import AppKit
import ClipVaultCore

/// Writes a history item back to the pasteboard, preserving rich/typed content where possible.
enum PasteboardWriter {
    @discardableResult
    static func write(_ item: ClipItem, plainText: Bool, store: HistoryStore) -> Bool {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()

        switch item.kind {
        case .text:
            guard let text = item.text ?? nonEmpty(item.displayText) else { return false }
            pasteboard.setString(text, forType: .string)

        case .link:
            guard let text = item.text ?? nonEmpty(item.displayText) else { return false }
            let item = NSPasteboardItem()
            item.setString(text, forType: .string)
            if let url = URL(string: text) {
                item.setString(url.absoluteString, forType: .URL)
            }
            pasteboard.writeObjects([item])

        case .richText:
            if plainText {
                guard let text = item.text ?? nonEmpty(item.displayText) else { return false }
                pasteboard.setString(text, forType: .string)
            } else {
                let pasteboardItem = NSPasteboardItem()
                if let text = item.text ?? nonEmpty(item.displayText) {
                    pasteboardItem.setString(text, forType: .string)
                }
                if let rtf = item.rtfData {
                    pasteboardItem.setData(rtf, forType: .rtf)
                }
                if let html = item.html {
                    pasteboardItem.setString(html, forType: .html)
                }
                guard pasteboardItem.types.contains(.string) || pasteboardItem.types.contains(.rtf) || pasteboardItem.types.contains(.html) else {
                    return false
                }
                pasteboard.writeObjects([pasteboardItem])
            }

        case .image:
            guard let url = store.imageURL(for: item),
                  let data = try? Data(contentsOf: url),
                  let image = NSImage(data: data) else { return false }
            let pasteboardItem = NSPasteboardItem()
            pasteboardItem.setData(data, forType: .png)
            if let tiff = image.tiffRepresentation {
                pasteboardItem.setData(tiff, forType: .tiff)
            }
            pasteboard.writeObjects([pasteboardItem])

        case .files:
            let urls = (item.fileURLStrings ?? []).map { URL(fileURLWithPath: $0) as NSURL }
            guard !urls.isEmpty else { return false }
            if plainText, let text = item.text ?? nonEmpty(item.displayText) {
                pasteboard.setString(text, forType: .string)
            } else {
                pasteboard.writeObjects(urls)
            }

        case .color:
            guard let hex = item.colorHex, let color = NSColor(hexString: hex) else { return false }
            pasteboard.writeObjects([color])
        }

        return true
    }

    private static func nonEmpty(_ string: String) -> String? {
        string.isEmpty ? nil : string
    }
}
