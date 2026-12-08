import SwiftUI
import AppKit
import ClipVaultCore

struct ClipRowView: View {
    let item: ClipItem
    let isSelected: Bool
    let isHovered: Bool
    let onPaste: () -> Void
    let onPastePlain: () -> Void
    let onTogglePin: () -> Void
    let onDelete: () -> Void
    let onOpen: () -> Void
    let onHover: (Bool) -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            leadingIcon

            VStack(alignment: .leading, spacing: 3) {
                Text(previewText)
                    .font(.system(size: 12.5))
                    .lineLimit(item.kind == .image ? 1 : 2)
                    .multilineTextAlignment(.leading)
                    .foregroundStyle(.primary)
                metadata
            }

            Spacer(minLength: 4)

            if isHovered || isSelected {
                HStack(spacing: 2) {
                    iconButton(
                        system: item.isPinned ? "pin.slash" : "pin",
                        help: item.isPinned ? "Unpin" : "Pin",
                        action: onTogglePin
                    )
                    iconButton(system: "trash", help: "Delete", action: onDelete)
                }
            } else if item.isPinned {
                Image(systemName: "pin.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(Color.accentColor.opacity(0.9))
                    .padding(.trailing, 2)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .frame(minHeight: 52)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(
                    isSelected
                        ? Color.accentColor.opacity(0.17)
                        : (isHovered ? Color.primary.opacity(0.055) : Color.clear)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(
                    isSelected ? Color.accentColor.opacity(0.33) : Color.clear,
                    lineWidth: 1
                )
        )
        .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        .onTapGesture(perform: onPaste)
        .onHover(perform: onHover)
        .contextMenu {
            Button("Paste") { onPaste() }
            if item.kind == .text || item.kind == .richText || item.kind == .link {
                Button("Paste as Plain Text") { onPastePlain() }
            }
            if (item.kind == .link && item.webURL != nil) || item.kind == .files {
                Divider()
                Button(item.kind == .link ? "Open Link" : "Show in Finder") { onOpen() }
            }
            Divider()
            Button(item.isPinned ? "Unpin" : "Pin") { onTogglePin() }
            Button("Delete", role: .destructive) { onDelete() }
        }
    }

    // MARK: - Leading icon

    @ViewBuilder
    private var leadingIcon: some View {
        switch item.kind {
        case .image:
            ImageTile(item: item)
        case .color:
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color(nsColor: NSColor(hexString: item.colorHex ?? "#888888") ?? .systemGray))
                .frame(width: 38, height: 38)
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
                )
        default:
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(kindStyle.tint.opacity(0.15))
                .frame(width: 38, height: 38)
                .overlay(
                    Image(systemName: kindStyle.icon)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(kindStyle.tint)
                )
        }
    }

    private var kindStyle: (icon: String, tint: Color) {
        switch item.kind {
        case .text: return ("text.alignleft", .blue)
        case .richText: return ("textformat", .purple)
        case .link: return ("link", .cyan)
        case .files: return ("doc.fill", .orange)
        case .image: return ("photo", .green)
        case .color: return ("paintpalette.fill", .pink)
        }
    }

    // MARK: - Text

    private var previewText: String {
        switch item.kind {
        case .image:
            if let width = item.imagePixelWidth, let height = item.imagePixelHeight {
                return "Image \(width)×\(height)"
            }
            return "Image"
        case .files:
            return item.displayText.sanitizedForDisplay
        case .color:
            return item.colorHex ?? "Color"
        default:
            let trimmed = (item.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return (trimmed.isEmpty ? item.displayText : trimmed).sanitizedForDisplay
        }
    }

    private var metadata: some View {
        HStack(spacing: 4) {
            Text(item.kindLabel)
            if let source = item.sourceAppName, !source.isEmpty {
                Text("·")
                Text(source.sanitizedForDisplay)
            }
            Text("·")
            Text(relativeTime)
        }
        .font(.system(size: 10))
        .foregroundStyle(.secondary)
        .lineLimit(1)
    }

    private var relativeTime: String {
        let interval = Date().timeIntervalSince(item.createdAt)
        if interval < 60 { return "just now" }
        return Self.relativeFormatter.localizedString(for: item.createdAt, relativeTo: Date())
    }

    private static let relativeFormatter: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter
    }()

    private func iconButton(system: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: system)
                .font(.system(size: 10, weight: .semibold))
                .frame(width: 22, height: 22)
                .background(Circle().fill(Color.primary.opacity(0.06)))
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .help(help)
    }
}

// MARK: - Thumbnails

private enum ThumbnailCache {
    static let cache: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 200
        return cache
    }()

    static func image(for item: ClipItem) -> NSImage? {
        let key = item.id.uuidString as NSString
        if let cached = cache.object(forKey: key) { return cached }
        guard let data = item.thumbnailData, let image = NSImage(data: data) else { return nil }
        cache.setObject(image, forKey: key)
        return image
    }
}

struct ImageTile: View {
    let item: ClipItem

    var body: some View {
        Group {
            if let image = ThumbnailCache.image(for: item) {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                Image(systemName: "photo")
                    .font(.system(size: 15))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: 38, height: 38)
        .background(Color.primary.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.1), lineWidth: 1)
        )
    }
}
