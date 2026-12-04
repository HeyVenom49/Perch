import SwiftUI
import AppKit

/// "Today ›": a section title that opens the full view.
public struct SectionTitle: View {
    let text: String
    let opens: Bool
    let action: () -> Void
    @ViewState private var hover = false
    public init(_ text: String, opens: Bool = true, action: @escaping () -> Void = {}) {
        self.text = text; self.opens = opens; self.action = action
    }
    public var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text(text).ptype(.sectionTitle)
                if opens { Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)) }
            }
            .foregroundStyle(hover ? Ink.primary : Ink.secondary)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(!opens)
        .onHover { hover = $0 }
        .accessibilityLabel(opens ? "\(text), open" : text)
    }
}

public struct CheckCircle: View {
    let done: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    public init(done: Bool) { self.done = done }
    public var body: some View {
        Image(systemName: done ? "checkmark.circle.fill" : "circle")
            .font(.system(size: 15))
            .foregroundStyle(done ? Ink.secondary : Ink.tertiary)
            .contentTransition(.symbolEffect(.replace.downUp))
            .symbolEffect(.bounce.down, options: .speed(1.4), value: reduceMotion ? false : done)
            .accessibilityLabel(done ? "Done" : "Not done")
    }
}

/// Capsule button: `.prominent` (white, black text) for the one main action, `.secondary` otherwise.
public struct PillButton: View {
    public enum Style { case prominent, secondary }
    let title: String
    let symbol: String?
    let style: Style
    let action: () -> Void
    public init(_ title: String, symbol: String? = nil, style: Style = .secondary, action: @escaping () -> Void = {}) {
        self.title = title; self.symbol = symbol; self.style = style; self.action = action
    }
    public var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let symbol { Image(systemName: symbol).font(.system(size: 10, weight: .semibold)) }
                Text(title).ptype(.button)
            }
            .foregroundStyle(style == .prominent ? Color.black : Ink.primary)
            .padding(.horizontal, 11).frame(height: 24)
            .background(style == .prominent ? AnyShapeStyle(Color.white) : AnyShapeStyle(Ink.fill), in: .capsule)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
    }
}

/// Plain text action ("Clear", "Plan my day").
public struct TextButton: View {
    let title: String
    let symbol: String?
    let action: () -> Void
    @ViewState private var hover = false
    public init(_ title: String, symbol: String? = nil, action: @escaping () -> Void = {}) {
        self.title = title; self.symbol = symbol; self.action = action
    }
    public var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let symbol { Image(systemName: symbol).font(.system(size: 11)) }
                Text(title).ptype(.meta)
            }
            .foregroundStyle(hover ? Ink.primary : Ink.secondary)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

public struct ColumnDivider: View {
    let height: CGFloat?
    public init(height: CGFloat? = nil) { self.height = height }
    public var body: some View {
        Rectangle().fill(Ink.hairline).frame(width: 1, height: height).padding(.horizontal, 18)
    }
}

public struct ArtworkView: View {
    let image: NSImage?
    let size: CGFloat
    let radius: CGFloat
    public init(image: NSImage?, size: CGFloat, radius: CGFloat = 14) { self.image = image; self.size = size; self.radius = radius }
    public var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
            } else {
                ZStack {
                    Ink.fill
                    Image(systemName: "music.note").font(.system(size: size * 0.32)).foregroundStyle(Ink.decorative)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(.rect(cornerRadius: radius, style: .continuous))
    }
}

/// A quiet row with a leading symbol ("+ Add task").
public struct PlaceholderRow: View {
    let symbol: String
    let text: String
    public init(symbol: String, text: String) { self.symbol = symbol; self.text = text }
    public var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 12, weight: .medium)).frame(width: 15)
            Text(text).ptype(.body)
        }
        .foregroundStyle(Ink.tertiary)
        .frame(height: 26)
    }
}

/// Text-only segmented control (Day / Week) that renders identically in snapshots and the app.
public struct SegmentedText: View {
    let options: [String]
    @Binding var selection: String
    public init(options: [String], selection: Binding<String>) { self.options = options; self._selection = selection }
    public var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.self) { o in
                Button { selection = o } label: {
                    Text(o).ptype(.button)
                        .foregroundStyle(o == selection ? Ink.primary : Ink.tertiary)
                        .padding(.horizontal, 10).frame(height: 20)
                        .background(o == selection ? Ink.fill : .clear, in: .rect(cornerRadius: 6))
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Ink.hairline))
    }
}

/// One task line: check circle, title, carried mark, time.
public struct TaskLine: View {
    let model: TaskRowModel
    let toggle: () -> Void
    @ViewState private var hover = false
    public init(_ model: TaskRowModel, toggle: @escaping () -> Void = {}) { self.model = model; self.toggle = toggle }
    public var body: some View {
        HStack(spacing: 10) {
            Button(action: toggle) { CheckCircle(done: model.done) }.buttonStyle(.plain)
            Text(model.title).ptype(.body)
                .foregroundStyle(model.done ? Ink.tertiary : Ink.primary)
                .strikethrough(model.done, color: Ink.tertiary)
                .lineLimit(1).truncationMode(.tail)
            Spacer(minLength: 6)
            if model.carried {
                Image(systemName: "arrow.uturn.backward").font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Ink.tertiary).accessibilityLabel("Carried over")
            }
            if let time = model.time {
                Text(time).ptype(.meta).monospacedDigit().foregroundStyle(Ink.secondary)
            }
        }
        .frame(height: 26)
        .padding(.horizontal, 6)
        .background(hover ? Ink.highlight : .clear, in: .rect(cornerRadius: 7))
        .padding(.horizontal, -6)
        .onHover { hover = $0 }
    }
}

/// Set by the snapshot tool: AppKit-backed views (scroll views) don't draw in `ImageRenderer`.
public struct PerchSnapshotModeKey: EnvironmentKey { public static let defaultValue = false }
public extension EnvironmentValues {
    var perchSnapshotMode: Bool {
        get { self[PerchSnapshotModeKey.self] }
        set { self[PerchSnapshotModeKey.self] = newValue }
    }
}

/// A ScrollView in the app; plain clipped content in snapshots.
public struct PScroll<Content: View>: View {
    let axis: Axis.Set
    let content: Content
    @Environment(\.perchSnapshotMode) private var snapshot
    public init(_ axis: Axis.Set = .vertical, @ViewBuilder content: () -> Content) { self.axis = axis; self.content = content() }
    public var body: some View {
        if snapshot {
            content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).clipped()
        } else {
            ScrollView(axis) { content }.scrollIndicators(.never)
        }
    }
}

/// Thin progress line (also the snapshot stand-in for the app's scrubber slider).
public struct ProgressLine: View {
    let progress: Double
    let tint: Color
    public init(progress: Double, tint: Color = Ink.secondary) { self.progress = progress; self.tint = tint }
    public var body: some View {
        Capsule().fill(Ink.hairline).frame(height: 3)
            .overlay(alignment: .leading) {
                GeometryReader { g in Capsule().fill(tint).frame(width: g.size.width * max(0, min(1, progress)), height: 3) }
            }
            .frame(height: 3)
    }
}
