import SwiftUI
import AppKit
import PerchCore

struct ShelfView: View {
    @Environment(ShelfService.self) private var shelf
    @ViewState private var targeted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Text("SHELF").font(.system(size: Theme.s(10), weight: .semibold)).tracking(1.2).foregroundStyle(Theme.secondary)
                if !shelf.items.isEmpty {
                    Text("\(shelf.items.count)").font(Theme.numeral(size: 10)).foregroundStyle(Theme.secondary)
                }
                Spacer()
                if !shelf.items.isEmpty {
                    DragOutView(urls: shelf.items.filter { !$0.isOnMissingVolume }.map(shelf.url(of:)),
                                onDragged: { op in shelf.dragEnded(shelf.items.filter { !$0.isOnMissingVolume }, operation: op) }) {
                        Label("Drag all", systemImage: "square.stack.3d.up")
                            .font(.system(size: Theme.s(11), weight: .medium)).foregroundStyle(Theme.text)
                            .padding(.horizontal, 10).padding(.vertical, 5)
                            .background(Theme.surface, in: .capsule)
                            .overlay(Capsule().strokeBorder(Theme.hairline))
                    }
                    .fixedSize()
                    SecondaryButton(title: "AirDrop", symbol: "dot.radiowaves.left.and.right") { shelf.airDrop(shelf.items) }
                    Button("Clear") { shelf.clear() }.buttonStyle(.plain)
                        .font(.system(size: Theme.s(11), weight: .semibold)).foregroundStyle(Theme.secondary)
                }
            }
            if let message = shelf.message {
                Text(message).font(.system(size: Theme.s(11))).foregroundStyle(Theme.amber)
            }
            if shelf.items.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "tray.and.arrow.down").font(.system(size: 26)).foregroundStyle(Theme.secondary.opacity(0.7))
                    Text("Drop files or folders on the notch.")
                        .font(.system(size: Theme.s(12), weight: .medium)).foregroundStyle(Theme.text)
                    Text("Then drag them into any folder to move them (⌥ to copy), or AirDrop them.")
                        .font(.system(size: Theme.s(11))).foregroundStyle(Theme.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.hairline, style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 10)], spacing: 10) {
                        ForEach(shelf.items) { item in
                            DragOutView(urls: item.isOnMissingVolume ? [] : [shelf.url(of: item)],
                                        onDragged: { op in shelf.dragEnded([item], operation: op) },
                                        onDoubleClick: { shelf.open(item) },
                                        menu: { menu(for: item) }) {
                                ShelfTile(item: item)
                            }
                            .frame(width: 92, height: 92)
                        }
                    }
                }
                .scrollIndicators(.never)
            }
        }
    }

    private func menu(for item: ShelfItem) -> NSMenu {
        let m = NSMenu()
        m.addItem(ClosureMenuItem("Open") { shelf.open(item) })
        m.addItem(ClosureMenuItem("Show in Finder") { shelf.reveal(item) })
        m.addItem(ClosureMenuItem("AirDrop…") { shelf.airDrop([item]) })
        m.addItem(.separator())
        m.addItem(ClosureMenuItem("Remove from Shelf") { shelf.remove([item.id]) })
        return m
    }
}

private struct ShelfTile: View {
    let item: ShelfItem
    var body: some View {
        VStack(spacing: 6) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: item.url.path))
                .resizable().aspectRatio(contentMode: .fit).frame(width: 44, height: 44)
                .opacity(item.isOnMissingVolume ? 0.35 : 1)
            Text(item.isOnMissingVolume ? "\(item.name)\n(drive not connected)" : item.name).font(.system(size: Theme.s(10))).foregroundStyle(Theme.text)
                .lineLimit(2).multilineTextAlignment(.center).truncationMode(.middle)
        }
        .padding(6)
        .frame(width: 92, height: 92)
        .background(Theme.surface, in: .rect(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.hairline))
    }
}

/// NSMenuItem that runs a closure.
final class ClosureMenuItem: NSMenuItem {
    private let handler: () -> Void
    init(_ title: String, _ handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(run), keyEquivalent: "")
        target = self
    }
    required init(coder: NSCoder) { fatalError() }
    @objc private func run() { handler() }
}
