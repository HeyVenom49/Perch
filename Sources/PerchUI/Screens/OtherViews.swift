import SwiftUI
import AppKit

// MARK: Notes

public struct NotesView: View {
    let model: NotesModel
    let select: (String) -> Void
    let editor: AnyView
    public init(model: NotesModel, select: @escaping (String) -> Void = { _ in }, editor: AnyView) {
        self.model = model; self.select = select; self.editor = editor
    }
    public var body: some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Notes").ptype(.heading).foregroundStyle(Ink.primary).padding(.bottom, 10)
                ForEach(model.days, id: \.id) { d in
                    Button { select(d.id) } label: {
                        Text(d.label).ptype(.body)
                            .fontWeight(d.id == model.selected ? .semibold : .regular)
                            .foregroundStyle(d.id == model.selected ? Ink.primary : Ink.tertiary)
                            .frame(maxWidth: .infinity, alignment: .leading).frame(height: 24).contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(width: 128, alignment: .topLeading)
            ColumnDivider()
            editor.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

/// Read-only note text (hover-open and snapshots).
public struct NoteText: View {
    let text: String
    public init(_ text: String) { self.text = text }
    public var body: some View {
        if text.isEmpty {
            Text("Write anything. ⌘↩ turns a line into a task.").ptype(.body).foregroundStyle(Ink.tertiary)
        } else {
            PScroll { Text(text).ptype(.body).foregroundStyle(Ink.primary).lineSpacing(3)
                .frame(maxWidth: .infinity, alignment: .topLeading) }
        }
    }
}

// MARK: Clips

public struct ClipsView: View {
    let clips: [ClipModel]
    let enabled: Bool
    let clear: () -> Void
    let turnOn: () -> Void
    let wrap: (UUID, AnyView) -> AnyView
    public init(clips: [ClipModel], enabled: Bool, clear: @escaping () -> Void = {}, turnOn: @escaping () -> Void = {},
                wrap: @escaping (UUID, AnyView) -> AnyView = { _, v in v }) {
        self.clips = clips; self.enabled = enabled; self.clear = clear; self.turnOn = turnOn; self.wrap = wrap
    }
    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("Clips").ptype(.heading).foregroundStyle(Ink.primary)
                if enabled && !clips.isEmpty { Text("\(clips.count)").ptype(.meta).foregroundStyle(Ink.tertiary) }
                Spacer()
                if enabled && !clips.isEmpty { TextButton("Clear", action: clear) }
            }
            if !enabled {
                Message(text: "Clips are off. Turn them on to keep your recent copies and screenshots here.") {
                    PillButton("Turn on", action: turnOn)
                }
            } else if clips.isEmpty {
                Text("Copy something or take a screenshot. Click one to copy it again, or drag it into any app.")
                    .ptype(.body).foregroundStyle(Ink.secondary).frame(maxWidth: 440, alignment: .leading)
            } else {
                PScroll(.horizontal) {
                    HStack(alignment: .top, spacing: 14) {
                        ForEach(clips) { c in wrap(c.id, AnyView(ClipTile(clip: c))) }
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }
}

struct ClipTile: View {
    let clip: ClipModel
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Group {
                switch clip.kind {
                case .text(let s):
                    Text(s).ptype(.meta).foregroundStyle(Ink.primary).lineLimit(5)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).padding(10)
                        .background(Ink.fill)
                case .link(let host, let path):
                    VStack(alignment: .leading, spacing: 3) {
                        Text(host).ptype(.itemTitle).foregroundStyle(Ink.primary).lineLimit(1)
                        Text(path).ptype(.meta).foregroundStyle(Ink.tertiary).lineLimit(2)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).padding(10).background(Ink.fill)
                case .image, .screenshot:
                    if let p = clip.preview { Image(nsImage: p).resizable().aspectRatio(contentMode: .fill) } else { Ink.fill }
                case .file:
                    ZStack { Ink.fill; if let p = clip.preview { Image(nsImage: p).resizable().aspectRatio(contentMode: .fit).padding(18) } }
                }
            }
            .frame(width: 136, height: 96)
            .clipShape(.rect(cornerRadius: 10, style: .continuous))
            HStack(spacing: 4) {
                Text(label).lineLimit(1)
                Spacer(minLength: 4)
                Text(clip.age)
            }
            .ptype(.meta).foregroundStyle(Ink.tertiary).frame(width: 136)
        }
    }
    private var label: String {
        switch clip.kind {
        case .text: "Text"; case .link: "Link"; case .image: "Image"; case .screenshot: "Screenshot"
        case .file(let name): name
        }
    }
}

// MARK: Shelf

public struct ShelfView: View {
    let items: [ShelfItemModel]
    let message: String?
    let airDrop: () -> Void
    let clear: () -> Void
    let dragAll: AnyView
    let wrap: (UUID, AnyView) -> AnyView
    public init(items: [ShelfItemModel], message: String? = nil, airDrop: @escaping () -> Void = {}, clear: @escaping () -> Void = {},
                dragAll: AnyView = AnyView(EmptyView()), wrap: @escaping (UUID, AnyView) -> AnyView = { _, v in v }) {
        self.items = items; self.message = message; self.airDrop = airDrop; self.clear = clear; self.dragAll = dragAll; self.wrap = wrap
    }
    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("Shelf").ptype(.heading).foregroundStyle(Ink.primary)
                if !items.isEmpty { Text("\(items.count)").ptype(.meta).foregroundStyle(Ink.tertiary) }
                Spacer()
                if !items.isEmpty {
                    dragAll
                    PillButton("AirDrop", symbol: "dot.radiowaves.left.and.right", action: airDrop)
                    TextButton("Clear", action: clear)
                }
            }
            if let message { Text(message).ptype(.meta).foregroundStyle(Ink.secondary) }
            if items.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "tray.and.arrow.down").font(.system(size: 24, weight: .light)).foregroundStyle(Ink.tertiary)
                    Text("Drop files here").ptype(.itemTitle).foregroundStyle(Ink.primary)
                    Text("Then drag them into any folder to move them, or send them with AirDrop.")
                        .ptype(.meta).foregroundStyle(Ink.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Ink.hairline, style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
            } else {
                PScroll {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 8)], spacing: 10) {
                        ForEach(items) { i in wrap(i.id, AnyView(ShelfTile(item: i))) }
                    }
                }
            }
        }
    }
}

struct ShelfTile: View {
    let item: ShelfItemModel
    var body: some View {
        VStack(spacing: 6) {
            Group {
                if let icon = item.icon { Image(nsImage: icon).resizable().aspectRatio(contentMode: .fit) }
                else { Image(systemName: "doc").font(.system(size: 30, weight: .light)).foregroundStyle(Ink.secondary) }
            }
            .frame(width: 48, height: 48).opacity(item.offline ? 0.35 : 1)
            Text(item.name).ptype(.meta).foregroundStyle(item.offline ? Ink.tertiary : Ink.primary)
                .lineLimit(2).multilineTextAlignment(.center).truncationMode(.middle)
            if item.offline { Text("Not connected").ptype(.meta).foregroundStyle(Ink.tertiary).lineLimit(1) }
        }
        .frame(width: 96, height: 100, alignment: .top)
        .contentShape(.rect)
    }
}

// MARK: Insights

public struct InsightsView: View {
    let model: InsightsModel
    public init(model: InsightsModel) { self.model = model }
    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Insights").ptype(.heading).foregroundStyle(Ink.primary).padding(.bottom, 14)
            HStack(alignment: .top, spacing: 40) {
                Stat(value: "\(model.doneToday)", label: "Done today")
                Stat(value: "\(model.doneWeek)", label: "Done this week")
                Stat(value: model.focusWeek, label: "Focus this week")
                Stat(value: "\(model.streak)", label: model.streak == 1 ? "Day streak" : "Days in a row")
            }
            .padding(.bottom, 22)
            let maxCount = max(1, model.bars.map(\.count).max() ?? 1)
            HStack(alignment: .bottom, spacing: 14) {
                ForEach(Array(model.bars.enumerated()), id: \.offset) { _, b in
                    VStack(spacing: 6) {
                        Text(b.count > 0 ? "\(b.count)" : " ").ptype(.meta).monospacedDigit().foregroundStyle(Ink.tertiary)
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(b.isToday ? Ink.primary : Color.white.opacity(0.35))
                            .frame(width: 26, height: max(3, 80 * CGFloat(b.count) / CGFloat(maxCount)))
                        Text(b.label).ptype(.meta).foregroundStyle(b.isToday ? Ink.primary : Ink.tertiary)
                    }
                }
            }
            .frame(height: 120, alignment: .bottom)
            Text(model.bestHours.map { "You focus best \($0)." } ?? "Run a few focus sessions and Perch will spot your best hours.")
                .ptype(.body).foregroundStyle(Ink.secondary).padding(.top, 14)
            Spacer(minLength: 0)
        }
    }
}

struct Stat: View {
    let value: String
    let label: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).ptype(.timer(30)).foregroundStyle(Ink.primary)
            Text(label).ptype(.meta).foregroundStyle(Ink.tertiary)
        }
    }
}
