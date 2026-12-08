import Foundation

/// The kind of content stored in a clipboard history item.
public enum ClipKind: String, Codable, CaseIterable, Hashable {
    case text
    case richText
    case link
    case image
    case files
    case color

    public var label: String {
        switch self {
        case .text: return "Text"
        case .richText: return "Rich Text"
        case .link: return "Link"
        case .image: return "Image"
        case .files: return "Files"
        case .color: return "Color"
        }
    }
}

/// A single entry in the clipboard history.
public struct ClipItem: Identifiable, Codable, Equatable {
    public var id: UUID
    public var kind: ClipKind
    public var text: String?
    public var rtfData: Data?
    public var html: String?
    public var imageFileName: String?
    public var thumbnailData: Data?
    public var imagePixelWidth: Int?
    public var imagePixelHeight: Int?
    public var fileURLStrings: [String]?
    public var colorHex: String?
    public var fingerprint: String
    public var createdAt: Date
    public var isPinned: Bool
    public var sourceAppName: String?
    public var sourceAppBundleID: String?

    public init(
        id: UUID = UUID(),
        kind: ClipKind,
        text: String? = nil,
        rtfData: Data? = nil,
        html: String? = nil,
        imageFileName: String? = nil,
        thumbnailData: Data? = nil,
        imagePixelWidth: Int? = nil,
        imagePixelHeight: Int? = nil,
        fileURLStrings: [String]? = nil,
        colorHex: String? = nil,
        fingerprint: String,
        createdAt: Date = Date(),
        isPinned: Bool = false,
        sourceAppName: String? = nil,
        sourceAppBundleID: String? = nil
    ) {
        self.id = id
        self.kind = kind
        self.text = text
        self.rtfData = rtfData
        self.html = html
        self.imageFileName = imageFileName
        self.thumbnailData = thumbnailData
        self.imagePixelWidth = imagePixelWidth
        self.imagePixelHeight = imagePixelHeight
        self.fileURLStrings = fileURLStrings
        self.colorHex = colorHex
        self.fingerprint = fingerprint
        self.createdAt = createdAt
        self.isPinned = isPinned
        self.sourceAppName = sourceAppName
        self.sourceAppBundleID = sourceAppBundleID
    }

    public var kindLabel: String { kind.label }

    /// A link that is safe to hand to the system for opening.
    public var webURL: URL? {
        guard kind == .link,
              let text,
              let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              url.host != nil else { return nil }
        return url
    }

    /// Text used for previews, search, and plain-text pastes.
    public var displayText: String {
        switch kind {
        case .text, .richText, .link:
            return text ?? ""
        case .image:
            if let width = imagePixelWidth, let height = imagePixelHeight {
                return "Image \(width)×\(height)"
            }
            return "Image"
        case .files:
            let names = (fileURLStrings ?? []).map { URL(fileURLWithPath: $0).lastPathComponent }
            guard let first = names.first else { return text ?? "Files" }
            if names.count == 1 { return first }
            return "\(first) + \(names.count - 1) more"
        case .color:
            return colorHex ?? "Color"
        }
    }

    /// Whether this item matches a search query and filter.
    public func matches(searchText: String, filter: ClipFilter) -> Bool {
        switch filter {
        case .all:
            break
        case .text:
            guard kind == .text || kind == .richText else { return false }
        case .links:
            guard kind == .link else { return false }
        case .images:
            guard kind == .image else { return false }
        case .files:
            guard kind == .files else { return false }
        case .pinned:
            guard isPinned else { return false }
        }

        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return true }

        var haystack = [displayText, kindLabel]
        if let text, !text.isEmpty { haystack.append(text) }
        if let sourceAppName, !sourceAppName.isEmpty { haystack.append(sourceAppName) }
        if let fileURLStrings { haystack.append(contentsOf: fileURLStrings) }
        if let colorHex { haystack.append(colorHex) }
        return haystack.contains { $0.localizedCaseInsensitiveContains(query) }
    }
}

/// Filter tabs shown in the clipboard panel.
public enum ClipFilter: String, CaseIterable, Codable, Identifiable {
    case all
    case text
    case links
    case images
    case files
    case pinned

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .all: return "All"
        case .text: return "Text"
        case .links: return "Links"
        case .images: return "Images"
        case .files: return "Files"
        case .pinned: return "Pinned"
        }
    }
}

/// Raw clipboard content captured by the monitor before it is persisted.
public struct ClipCandidate {
    public var kind: ClipKind
    public var text: String?
    public var rtfData: Data?
    public var html: String?
    public var imageData: Data?
    public var thumbnailData: Data?
    public var imagePixelWidth: Int?
    public var imagePixelHeight: Int?
    public var fileURLStrings: [String]?
    public var colorHex: String?
    public var fingerprint: String
    public var sourceAppName: String?
    public var sourceAppBundleID: String?

    public init(
        kind: ClipKind,
        text: String? = nil,
        rtfData: Data? = nil,
        html: String? = nil,
        imageData: Data? = nil,
        thumbnailData: Data? = nil,
        imagePixelWidth: Int? = nil,
        imagePixelHeight: Int? = nil,
        fileURLStrings: [String]? = nil,
        colorHex: String? = nil,
        fingerprint: String,
        sourceAppName: String? = nil,
        sourceAppBundleID: String? = nil
    ) {
        self.kind = kind
        self.text = text
        self.rtfData = rtfData
        self.html = html
        self.imageData = imageData
        self.thumbnailData = thumbnailData
        self.imagePixelWidth = imagePixelWidth
        self.imagePixelHeight = imagePixelHeight
        self.fileURLStrings = fileURLStrings
        self.colorHex = colorHex
        self.fingerprint = fingerprint
        self.sourceAppName = sourceAppName
        self.sourceAppBundleID = sourceAppBundleID
    }
}
