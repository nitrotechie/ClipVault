import XCTest
@testable import ClipVaultCore

final class HistoryStoreTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("ClipVaultTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func makeStore(limit: Int = 100) -> HistoryStore {
        HistoryStore(directoryURL: directory, limit: limit)
    }

    private func textCandidate(_ value: String) -> ClipCandidate {
        ClipCandidate(kind: .text, text: value, fingerprint: "text:\(value)")
    }

    func testAddsNewestFirst() {
        let store = makeStore()
        store.add(textCandidate("one"), now: Date(timeIntervalSince1970: 1))
        store.add(textCandidate("two"), now: Date(timeIntervalSince1970: 2))
        XCTAssertEqual(store.items.map(\.text), ["two", "one"])
    }

    func testDuplicateMovesToTopAndKeepsIdentity() {
        let store = makeStore()
        let first = store.add(textCandidate("one"), now: Date(timeIntervalSince1970: 1))
        store.add(textCandidate("two"), now: Date(timeIntervalSince1970: 2))
        let again = store.add(textCandidate("one"), now: Date(timeIntervalSince1970: 3))
        XCTAssertEqual(store.items.count, 2)
        XCTAssertEqual(again.id, first.id)
        XCTAssertEqual(store.items.first?.text, "one")
        XCTAssertEqual(store.items.first?.createdAt, Date(timeIntervalSince1970: 3))
    }

    func testTrimsUnpinnedItemsButKeepsPinned() {
        let store = makeStore(limit: 2)
        let pinned = store.add(textCandidate("pinned"))
        store.setPinned(true, for: pinned)
        store.add(textCandidate("a"))
        store.add(textCandidate("b"))
        store.add(textCandidate("c"))

        XCTAssertEqual(store.items.count, 3)
        XCTAssertTrue(store.items.contains { $0.text == "pinned" && $0.isPinned })
        XCTAssertEqual(store.items.filter { !$0.isPinned }.map(\.text), ["c", "b"])
    }

    func testPersistsAndReloads() {
        let store = makeStore()
        store.add(textCandidate("hello"))
        store.saveNow()

        let reloaded = makeStore()
        XCTAssertEqual(reloaded.items.count, 1)
        XCTAssertEqual(reloaded.items.first?.text, "hello")
    }

    func testClearKeepingPinned() {
        let store = makeStore()
        let pinned = store.add(textCandidate("keep"))
        store.setPinned(true, for: pinned)
        store.add(textCandidate("remove"))
        store.clear(keepingPinned: true)

        XCTAssertEqual(store.items.map(\.text), ["keep"])
    }

    func testImageFilesAreWrittenAndRemovedWhenTrimmed() throws {
        let store = makeStore(limit: 1)
        let firstCandidate = ClipCandidate(
            kind: .image,
            imageData: Data([0x01, 0x02]),
            thumbnailData: Data([0x03]),
            fingerprint: "image:1"
        )
        let secondCandidate = ClipCandidate(
            kind: .image,
            imageData: Data([0x04, 0x05]),
            thumbnailData: Data([0x06]),
            fingerprint: "image:2"
        )
        let firstItem = store.add(firstCandidate)
        let firstURL = try XCTUnwrap(store.imageURL(for: firstItem))
        XCTAssertTrue(FileManager.default.fileExists(atPath: firstURL.path))

        store.add(secondCandidate)
        XCTAssertFalse(FileManager.default.fileExists(atPath: firstURL.path))
    }

    func testImageFilesAreRemovedOnDelete() throws {
        let store = makeStore()
        let candidate = ClipCandidate(
            kind: .image,
            imageData: Data([0x01]),
            thumbnailData: Data([0x02]),
            fingerprint: "image:delete"
        )
        let item = store.add(candidate)
        let url = try XCTUnwrap(store.imageURL(for: item))
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))

        store.delete(item)
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }

    func testSearchAndFilters() {
        let link = ClipItem(kind: .link, text: "https://apple.com", fingerprint: "link")
        let text = ClipItem(kind: .text, text: "Hello world", fingerprint: "text")
        let pinnedImage = ClipItem(
            kind: .image,
            imagePixelWidth: 10,
            imagePixelHeight: 10,
            fingerprint: "image",
            isPinned: true
        )

        XCTAssertTrue(link.matches(searchText: "apple", filter: .links))
        XCTAssertFalse(link.matches(searchText: "", filter: .text))
        XCTAssertTrue(text.matches(searchText: "hello", filter: .text))
        XCTAssertTrue(pinnedImage.matches(searchText: "", filter: .pinned))
        XCTAssertFalse(pinnedImage.matches(searchText: "", filter: .text))
        XCTAssertTrue(pinnedImage.matches(searchText: "image", filter: .all))
        XCTAssertTrue(link.matches(searchText: "https://", filter: .all))
    }

    func testPinnedItemsDoNotCountTowardLimit() {
        let store = makeStore(limit: 1)
        let first = store.add(textCandidate("pin me"))
        store.setPinned(true, for: first)
        store.add(textCandidate("a"))
        store.add(textCandidate("b"))

        XCTAssertEqual(store.items.count, 2)
        XCTAssertEqual(store.items.filter(\.isPinned).count, 1)
        XCTAssertEqual(store.items.filter { !$0.isPinned }.count, 1)
    }

    func testStoragePermissionsAreRestricted() throws {
        let store = makeStore()
        store.add(textCandidate("private"))
        store.saveNow()

        let directoryPermissions = try FileManager.default
            .attributesOfItem(atPath: directory.path)[.posixPermissions] as? NSNumber
        let filePermissions = try FileManager.default
            .attributesOfItem(atPath: directory.appendingPathComponent("history.json").path)[.posixPermissions] as? NSNumber

        XCTAssertEqual(directoryPermissions?.intValue, 0o700)
        XCTAssertEqual(filePermissions?.intValue, 0o600)
    }

    func testHistoryIsExcludedFromBackups() throws {
        let store = makeStore()
        store.add(textCandidate("private"))
        store.saveNow()

        let directoryExcluded = try directory.resourceValues(forKeys: [.isExcludedFromBackupKey])
            .isExcludedFromBackup
        let fileExcluded = try directory.appendingPathComponent("history.json")
            .resourceValues(forKeys: [.isExcludedFromBackupKey])
            .isExcludedFromBackup

        XCTAssertEqual(directoryExcluded, true)
        XCTAssertEqual(fileExcluded, true)
    }

    func testImageURLRejectsPathTraversal() {
        let store = makeStore()
        let malicious = ClipItem(
            kind: .image,
            imageFileName: "../../etc/passwd",
            fingerprint: "image:malicious"
        )
        let safe = ClipItem(
            kind: .image,
            imageFileName: "abc.png",
            fingerprint: "image:safe"
        )

        XCTAssertNil(store.imageURL(for: malicious))
        XCTAssertEqual(store.imageURL(for: safe)?.lastPathComponent, "abc.png")
    }

    func testTamperedImageReferenceIsDroppedOnLoad() throws {
        let json = """
        {
          "version": 1,
          "items": [
            {
              "id": "\(UUID().uuidString)",
              "kind": "image",
              "imageFileName": "../../etc/passwd",
              "fingerprint": "image:tampered",
              "createdAt": 0,
              "isPinned": false
            }
          ]
        }
        """
        try json.data(using: .utf8)!.write(to: directory.appendingPathComponent("history.json"))

        let store = makeStore()
        XCTAssertTrue(store.items.isEmpty)
    }

    func testWebURLAllowsOnlyHTTPSchemes() {
        let safe = ClipItem(kind: .link, text: "https://example.com/path", fingerprint: "safe")
        let insecure = ClipItem(kind: .link, text: "http://example.com", fingerprint: "http")
        let file = ClipItem(kind: .link, text: "file:///etc/passwd", fingerprint: "file")
        let javascript = ClipItem(kind: .link, text: "javascript:alert(1)", fingerprint: "js")
        let text = ClipItem(kind: .text, text: "https://example.com", fingerprint: "text")

        XCTAssertEqual(safe.webURL?.host, "example.com")
        XCTAssertEqual(insecure.webURL?.host, "example.com")
        XCTAssertNil(file.webURL)
        XCTAssertNil(javascript.webURL)
        XCTAssertNil(text.webURL)
    }

    func testCorruptHistoryIsQuarantinedWithoutDeletingImages() throws {
        let imagesDirectory = directory.appendingPathComponent("images", isDirectory: true)
        try FileManager.default.createDirectory(at: imagesDirectory, withIntermediateDirectories: true)
        let orphan = imagesDirectory.appendingPathComponent("orphan.png")
        try Data([0x01, 0x02]).write(to: orphan)
        try Data("not valid json".utf8).write(to: directory.appendingPathComponent("history.json"))

        let store = makeStore()

        XCTAssertTrue(store.items.isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: orphan.path), "Images must survive a corrupt history file")
        let backups = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("history.corrupt-") }
        XCTAssertFalse(backups.isEmpty, "Corrupt history should be moved aside")
        let backupPermissions = try FileManager.default
            .attributesOfItem(atPath: backups[0].path)[.posixPermissions] as? NSNumber
        XCTAssertEqual(backupPermissions?.intValue, 0o600)
    }

    func testUnsupportedHistoryVersionIsQuarantined() throws {
        let json = """
        {"version": 99, "items": []}
        """
        try Data(json.utf8).write(to: directory.appendingPathComponent("history.json"))
        let store = makeStore()
        XCTAssertTrue(store.items.isEmpty)
        let backups = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("history.corrupt-") }
        XCTAssertFalse(backups.isEmpty)
    }
}
