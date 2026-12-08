import Combine
import Foundation

/// Persistent, capped clipboard history with pinned-item support.
public final class HistoryStore: ObservableObject {
    @Published public private(set) var items: [ClipItem] = []

    /// Maximum number of unpinned items. Pinned items do not count toward the cap.
    public var limit: Int {
        didSet {
            if limit < 0 { limit = 0 }
            guard limit != oldValue else { return }
            trim()
        }
    }

    public let directoryURL: URL
    public let imagesDirectoryURL: URL
    private let historyFileURL: URL
    private var saveWorkItem: DispatchWorkItem?
    private var shouldSkipOrphanCleanup = false

    public static var defaultDirectoryURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        return base.appendingPathComponent("ClipVault", isDirectory: true)
    }

    public init(directoryURL: URL = HistoryStore.defaultDirectoryURL, limit: Int = 100) {
        self.directoryURL = directoryURL
        self.imagesDirectoryURL = directoryURL.appendingPathComponent("images", isDirectory: true)
        self.historyFileURL = directoryURL.appendingPathComponent("history.json")
        self.limit = max(0, limit)

        createDirectoriesIfNeeded()
        hardenPermissions()
        load()
        trim()
        if !shouldSkipOrphanCleanup {
            cleanUpOrphanedImages()
        }
        hardenPermissions()
    }

    // MARK: - Mutations

    @discardableResult
    public func add(_ candidate: ClipCandidate, now: Date = Date()) -> ClipItem {
        if let index = items.firstIndex(where: { $0.fingerprint == candidate.fingerprint }) {
            var existing = items.remove(at: index)
            existing.createdAt = now
            if let text = candidate.text { existing.text = text }
            if let rtf = candidate.rtfData { existing.rtfData = rtf }
            if let html = candidate.html { existing.html = html }
            if let thumbnail = candidate.thumbnailData { existing.thumbnailData = thumbnail }
            if let width = candidate.imagePixelWidth { existing.imagePixelWidth = width }
            if let height = candidate.imagePixelHeight { existing.imagePixelHeight = height }
            if let name = candidate.sourceAppName { existing.sourceAppName = name }
            if let bundleID = candidate.sourceAppBundleID { existing.sourceAppBundleID = bundleID }
            items.insert(existing, at: 0)
            trim()
            scheduleSave()
            return existing
        }

        var item = ClipItem(
            kind: candidate.kind,
            text: candidate.text,
            rtfData: candidate.rtfData,
            html: candidate.html,
            thumbnailData: candidate.thumbnailData,
            imagePixelWidth: candidate.imagePixelWidth,
            imagePixelHeight: candidate.imagePixelHeight,
            fileURLStrings: candidate.fileURLStrings,
            colorHex: candidate.colorHex,
            fingerprint: candidate.fingerprint,
            sourceAppName: candidate.sourceAppName,
            sourceAppBundleID: candidate.sourceAppBundleID
        )

        if let imageData = candidate.imageData {
            let fileName = "\(item.id.uuidString).png"
            let url = imagesDirectoryURL.appendingPathComponent(fileName)
            do {
                try imageData.write(to: url, options: .atomic)
                hardenFile(at: url)
                item.imageFileName = fileName
            } catch {
                NSLog("ClipVault: failed to write image to disk")
            }
        }

        items.insert(item, at: 0)
        trim()
        scheduleSave()
        return item
    }

    public func setPinned(_ pinned: Bool, for item: ClipItem) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        guard items[index].isPinned != pinned else { return }
        items[index].isPinned = pinned
        if !pinned { trim() }
        scheduleSave()
    }

    public func delete(_ item: ClipItem) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        let removed = items.remove(at: index)
        deleteImage(for: removed)
        scheduleSave()
    }

    public func clear(keepingPinned: Bool) {
        let removed = keepingPinned ? items.filter { !$0.isPinned } : items
        guard !removed.isEmpty else { return }
        items.removeAll { !keepingPinned || !$0.isPinned }
        removed.forEach(deleteImage)
        scheduleSave()
        if !keepingPinned { cleanUpOrphanedImages() }
    }

    public func imageURL(for item: ClipItem) -> URL? {
        guard let fileName = item.imageFileName,
              let safeFileName = Self.safeImageFileName(fileName) else { return nil }
        return imagesDirectoryURL.appendingPathComponent(safeFileName)
    }

    // MARK: - Persistence

    public func saveNow() {
        saveWorkItem?.cancel()
        saveWorkItem = nil
        let snapshot = Snapshot(version: 1, items: items)
        do {
            let data = try JSONEncoder().encode(snapshot)
            try data.write(to: historyFileURL, options: .atomic)
            hardenFile(at: historyFileURL)
        } catch {
            NSLog("ClipVault: failed to save clipboard history")
        }
    }

    private func scheduleSave() {
        saveWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.saveNow()
        }
        saveWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    private struct Snapshot: Codable {
        var version: Int
        var items: [ClipItem]
    }

    private func load() {
        guard FileManager.default.fileExists(atPath: historyFileURL.path) else { return }
        guard let data = try? Data(contentsOf: historyFileURL),
              let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data) else {
            quarantineUnreadableHistory()
            return
        }
        guard snapshot.version == 1 else {
            quarantineUnreadableHistory()
            return
        }
        items = snapshot.items
            .compactMap { rawItem -> ClipItem? in
                var item = rawItem
                if item.kind == .image {
                    guard let rawName = item.imageFileName,
                          let safeName = Self.safeImageFileName(rawName) else { return nil }
                    let imageURL = imagesDirectoryURL.appendingPathComponent(safeName)
                    guard FileManager.default.fileExists(atPath: imageURL.path) else { return nil }
                    item.imageFileName = safeName
                } else {
                    // Only image items may reference files.
                    item.imageFileName = nil
                }
                return item
            }
            .sorted { $0.createdAt > $1.createdAt }
    }

    /// Moves a corrupt or unsupported history file aside so it is not overwritten.
    private func quarantineUnreadableHistory() {
        shouldSkipOrphanCleanup = true
        let fileManager = FileManager.default
        let timestamp = Int(Date().timeIntervalSince1970)
        var destination = directoryURL.appendingPathComponent("history.corrupt-\(timestamp).json")
        var attempt = 1
        while fileManager.fileExists(atPath: destination.path) {
            destination = directoryURL.appendingPathComponent("history.corrupt-\(timestamp)-\(attempt).json")
            attempt += 1
        }
        do {
            try fileManager.moveItem(at: historyFileURL, to: destination)
            hardenFile(at: destination)
            NSLog("ClipVault: unreadable history moved to backup")
        } catch {
            NSLog("ClipVault: could not quarantine unreadable history")
        }
    }

    // MARK: - Helpers

    /// Rejects path components and traversal sequences in persisted image names.
    private static func safeImageFileName(_ raw: String) -> String? {
        guard !raw.isEmpty,
              raw != ".",
              raw != "..",
              !raw.contains("/"),
              !raw.contains("\\"),
              !raw.contains("\0"),
              (raw as NSString).lastPathComponent == raw else { return nil }
        return raw
    }

    /// Restricts the store to the current user and keeps it out of backups.
    private func hardenPermissions() {
        let fileManager = FileManager.default
        for url in [directoryURL, imagesDirectoryURL] {
            try? fileManager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
            excludeFromBackup(url)
        }
        if fileManager.fileExists(atPath: historyFileURL.path) {
            hardenFile(at: historyFileURL)
        }
    }

    private func hardenFile(at url: URL) {
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        excludeFromBackup(url)
    }

    private func excludeFromBackup(_ url: URL) {
        var url = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? url.setResourceValues(values)
    }

    private func trim() {
        let cappedLimit = max(0, limit)
        var unpinnedCount = 0
        var kept: [ClipItem] = []
        var removed: [ClipItem] = []

        for item in items {
            if item.isPinned {
                kept.append(item)
                continue
            }
            if unpinnedCount < cappedLimit {
                unpinnedCount += 1
                kept.append(item)
            } else {
                removed.append(item)
            }
        }

        guard !removed.isEmpty else { return }
        items = kept
        removed.forEach(deleteImage)
        scheduleSave()
    }

    private func deleteImage(for item: ClipItem) {
        guard let url = imageURL(for: item) else { return }
        try? FileManager.default.removeItem(at: url)
    }

    private func createDirectoriesIfNeeded() {
        let fileManager = FileManager.default
        try? fileManager.createDirectory(
            at: directoryURL,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        try? fileManager.createDirectory(
            at: imagesDirectoryURL,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
    }

    private func cleanUpOrphanedImages() {
        let referenced = Set(items.compactMap(\.imageFileName))
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: imagesDirectoryURL,
            includingPropertiesForKeys: nil
        ) else { return }
        for file in files where !referenced.contains(file.lastPathComponent) {
            try? FileManager.default.removeItem(at: file)
        }
    }
}
