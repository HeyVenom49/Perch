import AppKit
import PerchCore

/// Holds files dropped on the notch; drag them out to move/copy, or AirDrop them.
@MainActor @Observable final class ShelfService {
    private(set) var shelf: Shelf
    private(set) var message: String?

    static var storeURL: URL {
        PlannerFile.defaultURL.deletingLastPathComponent().appendingPathComponent("shelf.json")
    }

    init() { shelf = Shelf.load(from: Self.storeURL) }

    var items: [ShelfItem] { shelf.items }

    func add(_ urls: [URL]) {
        let added = shelf.add(urls, at: Date())
        if added < urls.filter(\.isFileURL).count, shelf.items.count >= Shelf.limit {
            flash("The shelf holds up to \(Shelf.limit) items.")
        }
        save()
    }

    func remove(_ ids: [UUID]) { shelf.remove(ids); save() }
    func clear() { shelf.clear(); save() }

    var canAirDrop: Bool {
        NSSharingService(named: .sendViaAirDrop)?.canPerform(withItems: items.map(\.url)) ?? false
    }

    /// Opens the standard AirDrop window for these files.
    func airDrop(_ items: [ShelfItem]) {
        let urls = items.map(\.url).filter { FileManager.default.fileExists(atPath: $0.path) }
        guard !urls.isEmpty, let service = NSSharingService(named: .sendViaAirDrop) else {
            flash("Nothing to send.")
            return
        }
        guard service.canPerform(withItems: urls) else {
            flash("AirDrop isn't available. Check that Wi-Fi and Bluetooth are on and AirDrop is allowed in Control Centre.")
            return
        }
        NSApp.activate()   // the AirDrop picker needs Perch in front
        service.perform(withItems: urls)
    }

    func reveal(_ item: ShelfItem) { NSWorkspace.shared.activateFileViewerSelecting([item.url]) }
    func open(_ item: ShelfItem) { NSWorkspace.shared.open(item.url) }

    private func save() {
        do { try shelf.save(to: Self.storeURL) } catch { flash("Couldn't save the shelf: \(error.localizedDescription)") }
    }

    private func flash(_ s: String) {
        message = s
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
            MainActor.assumeIsolated { if self?.message == s { self?.message = nil } }
        }
    }
}
