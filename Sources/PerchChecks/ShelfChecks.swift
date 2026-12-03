import Foundation
import PerchCore

@MainActor func runShelfChecks() {
    func file(_ name: String, in dir: URL) -> URL {
        let u = dir.appendingPathComponent(name)
        try? Data(name.utf8).write(to: u)
        return u
    }
    suite("shelf add, dedupe, order") {
        let dir = tempFileURL().deletingLastPathComponent()
        let a = file("a.txt", in: dir), b = file("b.txt", in: dir)
        var shelf = Shelf()
        expectEqual(shelf.add([a, b], at: Date(timeIntervalSince1970: 1)), 2)
        expectEqual(shelf.add([a], at: Date(timeIntervalSince1970: 2)), 0, "same file not added twice")
        expectEqual(shelf.items.map(\.name), ["a.txt", "b.txt"], "kept in the order dropped")
        expectEqual(shelf.add([URL(string: "https://example.com")!], at: Date()), 0, "only local files")
    }
    suite("shelf remove and clear") {
        let dir = tempFileURL().deletingLastPathComponent()
        var shelf = Shelf()
        shelf.add([file("a.txt", in: dir), file("b.txt", in: dir), file("c.txt", in: dir)], at: Date())
        shelf.remove([shelf.items[1].id])
        expectEqual(shelf.items.map(\.name), ["a.txt", "c.txt"])
        shelf.clear()
        expect(shelf.items.isEmpty, "cleared")
    }
    suite("shelf persistence follows moved files and drops missing ones") {
        let dir = tempFileURL().deletingLastPathComponent()
        let store = dir.appendingPathComponent("shelf.json")
        let a = file("a.txt", in: dir), b = file("b.txt", in: dir)
        var shelf = Shelf()
        shelf.add([a, b], at: Date())
        try shelf.save(to: store)
        let moved = dir.appendingPathComponent("renamed.txt")
        try FileManager.default.moveItem(at: a, to: moved)
        try FileManager.default.removeItem(at: b)
        let loaded = Shelf.load(from: store)
        expectEqual(loaded.items.map(\.name), ["renamed.txt"], "moved file tracked by bookmark, deleted one dropped")
        expectEqual(loaded.items.first?.url.standardizedFileURL.path, moved.standardizedFileURL.path)
        expect(Shelf.load(from: dir.appendingPathComponent("missing.json")).items.isEmpty, "no file → empty")
    }
    suite("shelf caps at 100 items") {
        let dir = tempFileURL().deletingLastPathComponent()
        var shelf = Shelf()
        shelf.add((0..<105).map { file("f\($0).txt", in: dir) }, at: Date())
        expectEqual(shelf.items.count, Shelf.limit)
    }
}

@MainActor func runShelfFixChecks() {
    suite("items on an unplugged drive are kept") {
        let dir = tempFileURL().deletingLastPathComponent()
        let store = dir.appendingPathComponent("shelf.json")
        let offline = ShelfItem(id: UUID(), url: URL(fileURLWithPath: "/Volumes/PerchNotMounted-\(UUID().uuidString)/report.pdf"),
                                bookmark: nil, addedAt: Date())
        try JSONEncoder().encode([offline]).write(to: store)
        let loaded = Shelf.load(from: store)
        expectEqual(loaded.items.map(\.name), ["report.pdf"], "kept while the drive is away")
    }
    suite("damaged shelf file is set aside, not overwritten") {
        let dir = tempFileURL().deletingLastPathComponent()
        let store = dir.appendingPathComponent("shelf.json")
        try Data("{oops".utf8).write(to: store)
        expect(Shelf.load(from: store).items.isEmpty, "loads empty")
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        expect(names.contains { $0.hasPrefix("shelf.corrupt-") }, "damaged copy kept: \(names)")
    }
    suite("file reference URLs are normalised") {
        let dir = tempFileURL().deletingLastPathComponent()
        let f = dir.appendingPathComponent("ref.txt")
        try Data("x".utf8).write(to: f)
        let ref = (f as NSURL).fileReferenceURL()!
        var shelf = Shelf()
        shelf.add([ref], at: Date())
        expectEqual(shelf.items.first?.name, "ref.txt")
        expectEqual(shelf.add([f], at: Date()), 0, "same file via path isn't a duplicate")
    }
}
