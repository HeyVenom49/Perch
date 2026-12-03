import AppKit
import SwiftUI

/// AppKit drag source so dropping into a Finder folder can *move* files (SwiftUI drags only copy).
/// Finder chooses: same disk moves, other disk copies; hold ⌥ to copy, ⌘ to move.
struct DragOutView<Content: View>: NSViewRepresentable {
    let urls: [URL]
    var onDragged: (NSDragOperation) -> Void
    var onDoubleClick: () -> Void = {}
    var menu: () -> NSMenu? = { nil }
    @ViewBuilder var content: () -> Content

    func makeNSView(context: Context) -> DragSourceNSView {
        let v = DragSourceNSView()
        let host = NSHostingView(rootView: AnyView(content()))
        host.translatesAutoresizingMaskIntoConstraints = false
        v.addSubview(host)
        NSLayoutConstraint.activate([
            host.leadingAnchor.constraint(equalTo: v.leadingAnchor), host.trailingAnchor.constraint(equalTo: v.trailingAnchor),
            host.topAnchor.constraint(equalTo: v.topAnchor), host.bottomAnchor.constraint(equalTo: v.bottomAnchor),
        ])
        v.host = host
        update(v)
        return v
    }

    /// Size to the SwiftUI content (an NSView with internal Auto Layout has no intrinsic size).
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: DragSourceNSView, context: Context) -> CGSize? {
        nsView.host?.fittingSize
    }

    func updateNSView(_ v: DragSourceNSView, context: Context) {
        v.host?.rootView = AnyView(content())
        update(v)
    }

    private func update(_ v: DragSourceNSView) {
        v.urls = urls
        v.onDragged = onDragged
        v.onDoubleClick = onDoubleClick
        v.makeMenu = menu
    }
}

final class DragSourceNSView: NSView, NSDraggingSource {
    var host: NSHostingView<AnyView>?
    var urls: [URL] = []
    var onDragged: (NSDragOperation) -> Void = { _ in }
    var onDoubleClick: () -> Void = {}
    var makeMenu: () -> NSMenu? = { nil }
    private var downEvent: NSEvent?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    // Mouse events go to this view, not the hosted SwiftUI content.
    override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }

    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control), let menu = makeMenu() {   // ctrl-click = right-click
            NSMenu.popUpContextMenu(menu, with: event, for: self)
            return
        }
        downEvent = event
        if event.clickCount == 2 { onDoubleClick() }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let down = downEvent, !urls.isEmpty else { return }
        let dx = event.locationInWindow.x - down.locationInWindow.x, dy = event.locationInWindow.y - down.locationInWindow.y
        guard dx * dx + dy * dy > 9 else { return }
        downEvent = nil
        let items = urls.enumerated().map { i, url -> NSDraggingItem in
            let item = NSDraggingItem(pasteboardWriter: url as NSURL)
            let icon = NSWorkspace.shared.icon(forFile: url.path)
            let offset = CGFloat(min(i, 4)) * 4
            item.setDraggingFrame(NSRect(x: bounds.midX - 24 + offset, y: bounds.midY - 24 - offset, width: 48, height: 48),
                                  contents: icon)
            return item
        }
        beginDraggingSession(with: items, event: event, source: self)
    }

    override func menu(for event: NSEvent) -> NSMenu? { makeMenu() }

    func draggingSession(_ session: NSDraggingSession,
                         sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? [.copy, .move, .generic, .delete] : []   // .delete = drop on the Trash
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        if !operation.isEmpty { onDragged(operation) }   // dropped somewhere: the shelf decides what leaves
    }
}
