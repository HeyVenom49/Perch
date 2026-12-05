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
            VStack(alignment: .leading, spacing: 0) {
                // The day rows' highlight runs 8 pt past their text, so the heading lines up with the text.
                Text("Notes").ptype(.heading).foregroundStyle(Ink.primary).padding(.bottom, 10).padding(.leading, 8)
                PScroll {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(model.days, id: \.id) { d in NoteDayRow(day: d, selected: d.id == model.selected) { select(d.id) } }
                    }
                    .padding(.trailing, 14)
                }
            }
            .frame(width: 176, alignment: .topLeading)
            .padding(.leading, -8)
            ColumnDivider()
            VStack(alignment: .leading, spacing: 8) {
                editor.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                if model.words > 0 {
                    HStack {
                        Text(model.words == 1 ? "1 word" : "\(model.words) words").monospacedDigit()
                        Spacer(minLength: 8)
                        Text("⌘↩ turns a line into a task")
                    }
                    .ptype(.meta).foregroundStyle(Ink.tertiary)
                }
            }
        }
    }
}

/// A day in the Notes sidebar: its name, and the note's first line underneath.
struct NoteDayRow: View {
    let day: (id: String, label: String, preview: String)
    let selected: Bool
    let action: () -> Void
    @ViewState private var hover = false
    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 1) {
                Text(day.label).ptype(.body).fontWeight(selected ? .semibold : .regular)
                    .foregroundStyle(selected || hover ? Ink.primary : Ink.secondary)
                Text(day.preview.isEmpty ? "Empty" : day.preview).ptype(.meta)
                    .foregroundStyle(Ink.tertiary).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8).padding(.vertical, 5)
            .background(selected ? Ink.glassFill : .clear, in: .rect(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(selected ? Ink.glassStroke : .clear, lineWidth: 1))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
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
            let ns = text as NSString, r = Format.noteTitleRange(text)
            let title = ns.substring(with: r)
            let rest = ns.substring(from: r.length).trimmingCharacters(in: .newlines)
            PScroll {
                VStack(alignment: .leading, spacing: 8) {
                    if !title.isEmpty { Text(title).font(.system(size: 17, weight: .semibold)).foregroundStyle(Ink.primary) }
                    if !rest.isEmpty { Text(rest).ptype(.body).foregroundStyle(Ink.primary).lineSpacing(3) }
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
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
    @ViewState private var filterLabel = ClipFilter.all.label

    public var body: some View {
        let filters = ClipFilter.available(clips)
        let filter = filters.first { $0.label == filterLabel } ?? .all
        let shown = filter.matching(clips)
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 8) {
                Text("Clips").ptype(.heading).foregroundStyle(Ink.primary)
                if enabled && !clips.isEmpty { Text("\(clips.count)").ptype(.meta).foregroundStyle(Ink.tertiary) }
                if enabled && !filters.isEmpty {
                    SegmentedText(options: filters.map(\.label), selection: $filterLabel)
                        .background(Ink.glassFill, in: .rect(cornerRadius: 8)).padding(.leading, 10)
                }
                Spacer()
                if enabled && !clips.isEmpty { TextButton("Clear", action: clear) }
            }
            .frame(height: 26)
            if !enabled {
                Message(text: "Clips are off. Turn them on to keep your recent copies and screenshots here.") {
                    PillButton("Turn on", action: turnOn)
                }
            } else if clips.isEmpty {
                EmptyState(symbol: "doc.on.clipboard", title: "No clips yet",
                           text: "Copy something or take a screenshot. Click a clip to copy it again, or drag it into any app.")
            } else if let latest = shown.first {
                // The newest clip is the one you most likely want again: large, on the left. The rest in a grid.
                HStack(alignment: .top, spacing: 0) {
                    wrap(latest.id, AnyView(ClipTile(clip: latest, width: 236, height: 196, latest: true)))
                    ColumnDivider()
                    VStack(alignment: .leading, spacing: 10) {
                        if shown.count > 1 {
                            PScroll {
                                LazyVGrid(columns: [GridItem(.adaptive(minimum: 122), spacing: 12)], alignment: .leading, spacing: 12) {
                                    ForEach(shown.dropFirst()) { c in wrap(c.id, AnyView(ClipTile(clip: c, width: 122, height: 74))) }
                                }
                            }
                            Text("Click a clip to copy it again, or drag it into any app.")
                                .ptype(.meta).foregroundStyle(Ink.tertiary)
                        } else {
                            Spacer(minLength: 0)
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Your recent copies and screenshots collect here.").ptype(.body).foregroundStyle(Ink.secondary)
                                Text("Click a clip to copy it again, or drag it into any app.").ptype(.meta).foregroundStyle(Ink.tertiary)
                            }
                            Spacer(minLength: 0)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
            }
            if !enabled || clips.isEmpty { Spacer(minLength: 0) }
        }
    }
}

struct ClipTile: View {
    let clip: ClipModel
    var width: CGFloat = 136
    var height: CGFloat = 96
    /// The large newest clip: more text shows.
    var latest = false
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Group {
                switch clip.kind {
                case .text(let s):
                    Text(s).ptype(latest ? .body : .meta).foregroundStyle(Ink.primary).lineLimit(latest ? 9 : 3)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).padding(10)
                        .background(Ink.glassFill)
                case .link(let host, let path):
                    VStack(alignment: .leading, spacing: 3) {
                        Text(host).ptype(.itemTitle).foregroundStyle(Ink.primary).lineLimit(1)
                        Text(path).ptype(.meta).foregroundStyle(Ink.tertiary).lineLimit(2)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).padding(10).background(Ink.glassFill)
                case .image, .screenshot:
                    if let p = clip.preview { Image(nsImage: p).resizable().aspectRatio(contentMode: .fill) } else { Ink.glassFill }
                case .file:
                    ZStack { Ink.glassFill; if let p = clip.preview { Image(nsImage: p).resizable().aspectRatio(contentMode: .fit).padding(18) } }
                }
            }
            .frame(width: width, height: height)
            .clipShape(.rect(cornerRadius: latest ? 18 : 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: latest ? 18 : 14, style: .continuous).strokeBorder(Ink.glassStroke, lineWidth: 1))
            .shadow(color: .black.opacity(latest ? 0.45 : 0), radius: 14, y: 6)
            HStack(spacing: 4) {
                Text(label).lineLimit(1)
                Spacer(minLength: 4)
                Text(clip.age)
            }
            .ptype(.meta).foregroundStyle(Ink.tertiary).frame(width: width)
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
                EmptyState(symbol: "tray.and.arrow.down", title: "Drop files here",
                           text: "Then drag them into any folder to move them, or send them with AirDrop.")
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Ink.hairline, style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
            } else {
                PScroll {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: Self.columns),
                              alignment: .leading, spacing: 10) {
                        ForEach(items) { i in wrap(i.id, AnyView(ShelfTile(item: i))) }
                        // While the first row has room, it ends with a place to drop more.
                        if items.count < Self.columns { DropMore() }
                    }
                }
            }
        }
    }

    static let columns = 5
    /// How much an offline file's tile dims its text.
    /// Offline files dim only their icon; their text is already tertiary, the faintest readable level.
    public static func textDimming(offline: Bool) -> Double { 1 }
}

/// The tile after the last file while the first row has room, inviting more.
struct DropMore: View {
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "plus").font(.system(size: 16, weight: .medium))
            Text("Drop more")
        }
        .ptype(.meta).foregroundStyle(Ink.tertiary)
        .frame(maxWidth: .infinity).frame(height: 126)
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .strokeBorder(Color.white.opacity(0.22), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
    }
}

struct ShelfTile: View {
    let item: ShelfItemModel
    var body: some View {
        VStack(spacing: 4) {
            Group {
                if let icon = item.icon { Image(nsImage: icon).resizable().aspectRatio(contentMode: .fit) }
                else { Image(systemName: "doc").font(.system(size: 36, weight: .light)).foregroundStyle(Ink.secondary) }
            }
            .frame(width: 64, height: 64).opacity(item.offline ? 0.35 : 1).padding(.bottom, 2)
            Text(item.name).ptype(.meta).foregroundStyle(item.offline ? Ink.tertiary : Ink.primary)
                .lineLimit(2).multilineTextAlignment(.center).truncationMode(.middle)
            if let note = item.offline ? "Not connected" : item.detail {
                Text(note).ptype(.meta).monospacedDigit().foregroundStyle(Ink.tertiary).lineLimit(1)
            }
        }
        .padding(.top, 14)
        .frame(maxWidth: .infinity).frame(height: 126, alignment: .top)
        .background(Ink.glassFill, in: .rect(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Ink.glassStroke, lineWidth: 1))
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
            HStack(alignment: .top, spacing: 10) {
                Stat(value: "\(model.doneToday)", label: "Done today")
                Stat(value: "\(model.doneWeek)", label: "Done this week")
                Stat(value: model.focusWeek, label: "Focus this week")
                Stat(value: "\(model.streak)", label: model.streak == 1 ? "Day streak" : "Days in a row",
                     symbol: model.streak > 0 ? "flame.fill" : nil, accent: model.streak > 0)
            }
            .padding(.bottom, 10)
            HStack(alignment: .top, spacing: 10) {
                WeekBars(title: "Tasks done, last 7 days", bars: model.bars) { "\($0)" }
                WeekBars(title: "Focus, last 7 days", bars: model.focusBars) { Format.shortFocus(minutes: $0) }
            }
            Text(model.bestHours.map { "You focus best \($0)." } ?? "Run a few focus sessions and Perch will spot your best hours.")
                .ptype(.body).foregroundStyle(Ink.secondary).padding(.top, 12)
            Spacer(minLength: 0)
        }
    }
}

/// Seven days as bars, today in white; each bar labelled with its value.
struct WeekBars: View {
    let title: String
    let bars: [(label: String, count: Int, isToday: Bool)]
    let value: (Int) -> String
    var body: some View {
        let maxCount = max(1, bars.map(\.count).max() ?? 1)
        let empty = bars.allSatisfy { $0.count == 0 }
        VStack(alignment: .leading, spacing: 8) {
            Text(title).ptype(.meta).foregroundStyle(Ink.tertiary)
            HStack(alignment: .bottom, spacing: 12) {
                ForEach(Array(bars.enumerated()), id: \.offset) { _, b in
                    VStack(spacing: 6) {
                        Text(b.count > 0 ? value(b.count) : " ").ptype(.meta).monospacedDigit().foregroundStyle(Ink.tertiary)
                            .lineLimit(1).fixedSize()
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(b.isToday ? Ink.accent : Color.white.opacity(0.3))
                            .frame(width: 28, height: max(3, 80 * CGFloat(b.count) / CGFloat(maxCount)))
                        Text(b.label).ptype(.meta).foregroundStyle(b.isToday ? Ink.primary : Ink.tertiary)
                    }
                    .frame(width: 30)
                }
            }
            .frame(height: empty ? 44 : 112, alignment: .bottom)   // no tall empty box before there's anything to show
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glass()
    }
}

struct Stat: View {
    let value: String
    let label: String
    var symbol: String? = nil
    var accent = false
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(value).ptype(.timer(26)).lineLimit(1).minimumScaleFactor(0.6)
                if let symbol { Image(systemName: symbol).font(.system(size: 15)) }
            }
            .foregroundStyle(accent ? Ink.accent : Ink.primary)
            Text(label).ptype(.meta).foregroundStyle(Ink.tertiary).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glass(radius: 14, padding: 12)
    }
}
