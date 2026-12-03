import Foundation

/// A file or folder held on the notch shelf (a reference to it, not a copy).
public struct ShelfItem: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var url: URL
    public var bookmark: Data?
    public var addedAt: Date
    public var name: String { url.lastPathComponent }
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
        let existing = Set(items.map { $0.url.standardizedFileURL.path })
        for url in urls where url.isFileURL && !existing.contains(url.standardizedFileURL.path) {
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

    /// Loads the shelf, following files that moved (bookmarks) and dropping ones that no longer exist.
    public static func load(from url: URL) -> Shelf {
        var shelf = Shelf()
        guard let data = try? Data(contentsOf: url),
              let saved = try? JSONDecoder().decode([ShelfItem].self, from: data) else { return shelf }
        for var item in saved {
            if let bm = item.bookmark {
                var stale = false
                if let resolved = try? URL(resolvingBookmarkData: bm, options: [.withoutUI], relativeTo: nil,
                                           bookmarkDataIsStale: &stale) {
                    item.url = resolved
                    if stale { item.bookmark = try? resolved.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) }
                }
            }
            if FileManager.default.fileExists(atPath: item.url.path) { shelf.items.append(item) }
        }
        return shelf
    }
}
