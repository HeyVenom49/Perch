import Foundation

/// Crash-safe JSON storage: atomic writes, previous version kept as `.bak`,
/// unreadable files moved aside (never overwritten with empty data).
public struct PlannerFile: Sendable {
    public enum LoadResult: Equatable, Sendable {
        case loaded(PlannerData)
        case missing
        case recoveredFromBackup(PlannerData, corruptCopy: URL)
        case unrecoverable(corruptCopy: URL)
        /// Unreadable and couldn't be moved aside: the caller must not save over it.
        case unreadableInPlace
    }

    public let url: URL
    public init(url: URL) { self.url = url }

    public static var defaultURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Perch", isDirectory: true)
            .appendingPathComponent("perch.json")
    }

    var backupURL: URL { url.appendingPathExtension("bak") }

    static func encoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .secondsSince1970
        return e
    }

    static func decode(_ data: Data) throws -> PlannerData {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .secondsSince1970
        return try d.decode(PlannerData.self, from: data)
    }

    public func load() -> LoadResult {
        let fm = FileManager.default
        guard fm.fileExists(atPath: url.path) else { return .missing }
        if let data = try? Data(contentsOf: url), let decoded = try? Self.decode(data) {
            return .loaded(decoded)
        }
        let stamp = Self.stampFormatter().string(from: Date())
        var corrupt = url.deletingLastPathComponent().appendingPathComponent("perch.corrupt-\(stamp).json")
        var n = 1
        while fm.fileExists(atPath: corrupt.path) {
            corrupt = url.deletingLastPathComponent().appendingPathComponent("perch.corrupt-\(stamp)-\(n).json"); n += 1
        }
        do { try fm.moveItem(at: url, to: corrupt) } catch { return .unreadableInPlace }
        if let data = try? Data(contentsOf: backupURL), let decoded = try? Self.decode(data) {
            return .recoveredFromBackup(decoded, corruptCopy: corrupt)
        }
        // An unreadable backup is moved aside too, so later saves can never overwrite it.
        if fm.fileExists(atPath: backupURL.path) {
            let bakAside = url.deletingLastPathComponent().appendingPathComponent("perch.bak-corrupt-\(stamp).json")
            try? fm.moveItem(at: backupURL, to: bakAside)
        }
        return .unrecoverable(corruptCopy: corrupt)
    }

    public func save(_ data: PlannerData) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let existing = try? Data(contentsOf: url), (try? Self.decode(existing)) != nil {
            try existing.write(to: backupURL, options: .atomic)
        }
        try Self.encoder().encode(data).write(to: url, options: .atomic)
    }

    static func stampFormatter() -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd-HHmmss"
        return f
    }
}
