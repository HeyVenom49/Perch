import SwiftUI

/// The black panel: top band beside the notch (date or back, quiet words, settings) + the place's content.
public struct PanelFrame<Content: View>: View {
    let place: Place
    let date: String
    let notchGap: CGFloat
    let open: (Place) -> Void
    let settings: () -> Void
    let height: CGFloat?
    let drawsBackground: Bool
    let showsNavigation: Bool
    let wash: Color?
    let content: Content

    /// `height: nil` hugs the content (Home); full views pass their fixed height.
    /// `drawsBackground: false` when the host draws the (animated) black shape itself.
    public init(place: Place, date: String, height: CGFloat? = nil, notchGap: CGFloat = 200, drawsBackground: Bool = true,
                showsNavigation: Bool = true, wash: Color? = nil, open: @escaping (Place) -> Void = { _ in },
                settings: @escaping () -> Void = {}, @ViewBuilder content: () -> Content) {
        self.drawsBackground = drawsBackground
        self.showsNavigation = showsNavigation
        self.wash = wash
        self.place = place; self.date = date; self.height = height; self.notchGap = notchGap; self.open = open; self.settings = settings
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                if place == .home {
                    Text(date).ptype(.body).foregroundStyle(Ink.secondary).lineLimit(1)
                } else {
                    TextButton("Home", symbol: "chevron.left") { open(.home) }   // Esc is handled by the app
                }
                Spacer(minLength: notchGap)
                if showsNavigation {
                HStack(spacing: 16) {
                    ForEach(Place.topWords, id: \.self) { p in TopWord(place: p, selected: p == place) { open(p) } }
                    Button(action: settings) {
                        Image(systemName: "gearshape").font(.system(size: 13)).foregroundStyle(Ink.tertiary)
                            .frame(width: 20, height: 20).contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Settings")
                }
                }
            }
            .frame(height: 32)
            .padding(.horizontal, 22)

            content
                .padding(.horizontal, 26)
                .padding(.top, 12)
                .padding(.bottom, 22)
                .frame(maxWidth: .infinity, maxHeight: height == nil ? nil : .infinity, alignment: .topLeading)
        }
        .frame(width: 720, height: height)
        .fixedSize(horizontal: false, vertical: height == nil)
        .background { CoverWash(color: place == .home ? wash : nil).clipShape(NotchPanelShape()).allowsHitTesting(false) }
        .background(drawsBackground ? Ink.panel : .clear, in: NotchPanelShape())
    }
}

struct TopWord: View {
    let place: Place
    let selected: Bool
    let action: () -> Void
    @ViewState private var hover = false
    var body: some View {
        Button(action: action) {
            Text(place.title).ptype(.body)
                .fontWeight(selected ? .semibold : .regular)
                .foregroundStyle(selected || hover ? Ink.primary : Ink.tertiary)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}
