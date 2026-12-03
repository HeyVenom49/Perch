import AppKit
import PerchCore

/// Holds files dropped on the notch; drag them out to move/copy, or AirDrop them.
@MainActor @Observable final class ShelfService: NSObject, NSSharingServiceDelegate {
    private(set) var shelf: Shelf
    private(set) var message: String?

    static var storeURL: URL {
        PlannerFile.defaultURL.deletingLastPathComponent().appendingPathComponent("shelf.json")
    }

    override init() {
        shelf = Shelf.load(from: Self.storeURL)
        super.init()
        if !shelf.items.isEmpty { save() }   // keeps bookmarks refreshed during load
    }

    func url(of item: ShelfItem) -> URL { Shelf.currentURL(of: item) }

    @ObservationIgnored private var icons: [String: NSImage] = [:]
    /// Finder icon for an item, looked up once per path.
    func icon(for item: ShelfItem) -> NSImage {
        let path = url(of: item).path
        if let i = icons[path] { return i }
        let i = NSWorkspace.shared.icon(forFile: path)
        icons[path] = i
        return i
    }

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

    /// Opens the standard AirDrop window for these files.
    func airDrop(_ items: [ShelfItem]) {
        let urls = items.map(url(of:)).filter { FileManager.default.fileExists(atPath: $0.path) }
        guard !urls.isEmpty, let service = NSSharingService(named: .sendViaAirDrop) else {
            flash("Nothing to send.")
            return
        }
        guard service.canPerform(withItems: urls) else {
            flash("AirDrop isn't available. Check that Wi-Fi and Bluetooth are on and AirDrop is allowed in Control Centre.")
            return
        }
        NotchController.systemWindowActive = true
        service.delegate = self
        NSApp.activate()   // the AirDrop picker needs Perch in front
        service.perform(withItems: urls)
    }

    nonisolated func sharingService(_ sharingService: NSSharingService, didShareItems items: [Any]) {
        MainActor.assumeIsolated { airDropEnded() }
    }

    nonisolated func sharingService(_ sharingService: NSSharingService, didFailToShareItems items: [Any], error: Error) {
        let cancelled = (error as NSError).code == NSUserCancelledError
        MainActor.assumeIsolated {
            if !cancelled { flash("AirDrop didn't finish: \(error.localizedDescription)") }
            airDropEnded()
        }
    }

    private func airDropEnded() {
        NotchController.systemWindowActive = false
        FocusReturn.shared.handBack()   // back to the app you were using
    }

    /// Called when a drag from the shelf ends. Copies (and drops on the Trash) remove the item at once;
    /// for a move, the item leaves only once the file has really gone from its old place.
    func dragEnded(_ items: [ShelfItem], operation: NSDragOperation) {
        if operation.contains(.delete) || (operation.contains(.copy) && !operation.contains(.move)) {
            remove(items.map(\.id))
            return
        }
        let paths = items.map { url(of: $0).path }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                let moved = zip(items, paths).filter { !FileManager.default.fileExists(atPath: $0.1) }.map(\.0.id)
                self.remove(moved)
                if moved.count < items.count {
                    self.flash("Finder didn't move \(items.count - moved.count == 1 ? "it" : "some items"), so \(items.count - moved.count == 1 ? "it's" : "they're") still on the shelf.")
                }
            }
        }
    }

    func reveal(_ item: ShelfItem) { NSWorkspace.shared.activateFileViewerSelecting([url(of: item)]) }
    func open(_ item: ShelfItem) {
        if item.isOnMissingVolume { flash("\(item.name) is on a drive that isn't connected."); return }
        NSWorkspace.shared.open(url(of: item))
    }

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
