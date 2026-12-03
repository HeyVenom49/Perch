import Foundation

/// A file or folder held on the notch shelf (a reference to it, not a copy).
public struct ShelfItem: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var url: URL
    public var bookmark: Data?
    public var addedAt: Date
    public var name: String { url.lastPathComponent }

    public init(id: UUID, url: URL, bookmark: Data?, addedAt: Date) {
        self.id = id; self.url = url; self.bookmark = bookmark; self.addedAt = addedAt
    }

    /// The item's volume (e.g. an external drive or network share) isn't mounted right now.
    public var isOnMissingVolume: Bool { Shelf.volumeIsMissing(for: url) }
}

/// Files dropped on the notch, waiting to be dragged somewhere or AirDropped.
public struct Shelf: Sendable {
    public static let limit = 100
    public private(set) var items: [ShelfItem] = []
    public init() {}

    /// Adds local files/folders not already on the shelf. Returns how many were added.
    @discardableResult
    public mutating func add(_ urls: [URL], at date: Date) -> Int {
        var added = 0
        var existing = Set(items.map { $0.url.standardizedFileURL.path })
        // Drops can deliver file-reference URLs (file:///.file/id=…); use real paths.
        let paths = urls.filter(\.isFileURL).map { (($0 as NSURL).filePathURL ?? $0).standardizedFileURL }
        for url in paths where !existing.contains(url.path) {
            existing.insert(url.path)
            guard items.count < Self.limit else { break }
            let bookmark = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
            items.append(ShelfItem(id: UUID(), url: url, bookmark: bookmark, addedAt: date))
            added += 1
        }
        return added
    }

    public mutating func remove(_ ids: [UUID]) {
        let gone = Set(ids)
        items.removeAll { gone.contains($0.id) }
    }

    public mutating func clear() { items.removeAll() }

    public func save(to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(items).write(to: url, options: .atomic)
    }

    /// Loads the shelf, following files that moved (bookmarks). Deleted files are dropped; files on a
    /// drive that's currently unplugged are kept. A damaged file is set aside, never overwritten.
    public static func load(from url: URL) -> Shelf {
        var shelf = Shelf()
        guard let data = try? Data(contentsOf: url) else { return shelf }
        guard let saved = try? JSONDecoder().decode([ShelfItem].self, from: data) else {
            let aside = url.deletingLastPathComponent()
                .appendingPathComponent("shelf.corrupt-\(Int(Date().timeIntervalSince1970)).json")
            try? FileManager.default.moveItem(at: url, to: aside)
            return shelf
        }
        for var item in saved {
            if item.isOnMissingVolume { shelf.items.append(item); continue }
            if let bm = item.bookmark {
                var stale = false
                // Never mount network shares or show UI while loading.
                if let resolved = try? URL(resolvingBookmarkData: bm, options: [.withoutUI, .withoutMounting],
                                           relativeTo: nil, bookmarkDataIsStale: &stale) {
                    item.url = resolved
                    if stale { item.bookmark = try? resolved.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) }
                }
            }
            if FileManager.default.fileExists(atPath: item.url.path) { shelf.items.append(item) }
        }
        return shelf
    }

    /// True for paths under /Volumes/<name>/ when that volume isn't mounted.
    public static func volumeIsMissing(for url: URL) -> Bool {
        let parts = url.standardizedFileURL.pathComponents   // ["/", "Volumes", name, ...]
        guard parts.count > 3, parts[1] == "Volumes" else { return false }
        return !FileManager.default.fileExists(atPath: "/Volumes/" + parts[2])
    }

    /// Current location of an item (follows a rename or move since it was shelved).
    public static func currentURL(of item: ShelfItem) -> URL {
        if FileManager.default.fileExists(atPath: item.url.path) { return item.url }
        guard let bm = item.bookmark else { return item.url }
        var stale = false
        return (try? URL(resolvingBookmarkData: bm, options: [.withoutUI, .withoutMounting], relativeTo: nil,
                         bookmarkDataIsStale: &stale)) ?? item.url
    }
}
