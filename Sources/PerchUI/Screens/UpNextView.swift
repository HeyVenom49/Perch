import SwiftUI

public struct UpNextActions {
    public var join: (URL) -> Void = { _ in }
    public var requestAccess: () -> Void = {}
    public var openPrivacy: () -> Void = {}
    public init() {}
}

/// The next two weeks, grouped by day.
public struct UpNextView: View {
    let model: UpNextModel
    let actions: UpNextActions
    public init(model: UpNextModel, actions: UpNextActions = UpNextActions()) { self.model = model; self.actions = actions }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Up next").ptype(.heading).foregroundStyle(Ink.primary).padding(.bottom, 10)
            switch model.access {
            case .notDetermined:
                Message(text: "Show the meetings from your Mac's calendars here too, with a Join button and a heads-up before they start.") {
                    PillButton("Show my calendar", style: .prominent, action: actions.requestAccess)
                }
                .padding(.bottom, 14)
            case .denied:
                Message(text: "Calendar access is off. Turn it on in System Settings › Privacy & Security › Calendars.") {
                    PillButton("Open Privacy Settings", action: actions.openPrivacy)
                }
                .padding(.bottom, 14)
            case .granted:
                EmptyView()
            }
            if model.days.isEmpty && model.access == .granted {
                Text("Nothing on your calendar for the next two weeks.").ptype(.body).foregroundStyle(Ink.secondary)
            }
            if !model.days.isEmpty {
                PScroll {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(Array(model.days.enumerated()), id: \.offset) { _, day in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(day.heading).ptype(.sectionTitle).foregroundStyle(Ink.secondary).padding(.bottom, 4)
                                ForEach(day.events) { EventLine(event: $0, join: actions.join) }
                            }
                        }
                    }
                }
            }
        }
    }
}

struct EventLine: View {
    let event: EventModel
    let join: (URL) -> Void
    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 1.5).fill(Color(hex: event.colorHex) ?? Ink.secondary).frame(width: 3, height: 28)
            Text(event.timeRange).ptype(.meta).monospacedDigit().foregroundStyle(Ink.secondary).frame(width: 96, alignment: .leading)
            VStack(alignment: .leading, spacing: 1) {
                Text(event.title).ptype(.body).foregroundStyle(Ink.primary).lineLimit(1)
                if let loc = event.location, !loc.isEmpty, event.joinURL == nil {
                    Text(loc).ptype(.meta).foregroundStyle(Ink.tertiary).lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            if event.isLive {
                HStack(spacing: 5) { Circle().fill(Ink.live).frame(width: 6, height: 6); Text("Now").ptype(.meta).foregroundStyle(Ink.live) }
            }
            if let url = event.joinURL {
                PillButton("Join", symbol: "video.fill", style: event.isLive ? .prominent : .secondary) { join(url) }
            }
        }
        .frame(height: 36)
    }
}

struct Message<Action: View>: View {
    let text: String
    @ViewBuilder let action: Action
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(text).ptype(.body).foregroundStyle(Ink.secondary).frame(maxWidth: 420, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            action
        }
    }
}
