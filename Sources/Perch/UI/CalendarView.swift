import SwiftUI
import AppKit
import PerchCore

struct CalendarView: View {
    @Environment(CalendarService.self) private var calendar
    @Environment(PlannerStore.self) private var store

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let groups = CalendarQueries.upcoming(calendar.events, now: context.date, days: CalendarService.windowDays)
            let next = CalendarQueries.next(calendar.events, now: context.date)
            VStack(alignment: .leading, spacing: 8) {
                accessNotice
                if groups.isEmpty && calendar.access != .notDetermined {
                    Text(calendar.access == .granted || !calendar.icsURLs.isEmpty
                         ? "Nothing on your calendar for the next two weeks." : "")
                        .font(.system(size: Theme.s(12))).foregroundStyle(Theme.secondary)
                        .padding(.top, 6)
                }
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12, pinnedViews: []) {
                        ForEach(groups, id: \.day) { group in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(dayLabel(group.day).uppercased())
                                    .font(.system(size: Theme.s(10), weight: .semibold)).tracking(1.2)
                                    .foregroundStyle(Theme.secondary)
                                    .padding(.leading, 8)
                                ForEach(group.events) { e in
                                    EventRow(event: e, isNext: e.id == next?.id, now: context.date)
                                }
                            }
                        }
                    }
                }
                .scrollIndicators(.never)
            }
        }
    }

    @ViewBuilder private var accessNotice: some View {
        switch calendar.access {
        case .notDetermined:
            HStack(spacing: 10) {
                Image(systemName: "calendar").foregroundStyle(Theme.amber)
                Text("See your next meetings here, with a Join button and a heads-up before they start.")
                    .font(.system(size: Theme.s(12))).foregroundStyle(Theme.text)
                Spacer()
                PrimaryButton(title: "Show my calendar", symbol: nil) { Task { await calendar.requestAccess() } }
            }
            .padding(10).background(Theme.surface, in: .rect(cornerRadius: 10))
        case .denied:
            HStack(spacing: 10) {
                Image(systemName: "lock").foregroundStyle(Theme.amber)
                Text("Calendar access is off. Turn on Perch in System Settings › Privacy & Security › Calendars.")
                    .font(.system(size: Theme.s(12))).foregroundStyle(Theme.text)
                Spacer()
                SecondaryButton(title: "Open Settings", symbol: nil) {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")!)
                }
            }
            .padding(10).background(Theme.surface, in: .rect(cornerRadius: 10))
        case .granted:
            EmptyView()
        }
    }

    private func dayLabel(_ d: DayKey) -> String {
        if d == store.today { return "Today" }
        if d == store.today.adding(days: 1) { return "Tomorrow" }
        return d.startDate().formatted(.dateTime.weekday(.wide).day().month(.abbreviated))
    }
}

struct EventRow: View {
    let event: CalendarEvent
    let isNext: Bool
    let now: Date

    var body: some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 2)
                .fill(Color(hex: event.colorHex) ?? Theme.secondary)
                .frame(width: 3, height: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(event.title).font(.system(size: Theme.s(13), weight: isNext ? .semibold : .regular))
                    .foregroundStyle(Theme.text).lineLimit(1)
                HStack(spacing: 6) {
                    Text(timeText).font(Theme.numeral(size: 11))
                    if let loc = event.location, !loc.isEmpty, event.joinURL == nil || !loc.contains("http") {
                        Text("· \(loc)").lineLimit(1)
                    }
                }
                .font(.system(size: Theme.s(11)))
                .foregroundStyle(Theme.secondary)
            }
            Spacer()
            if isNext, event.start > now {
                Text(relative).font(.system(size: Theme.s(10), weight: .semibold)).foregroundStyle(Theme.amber)
            }
            if let join = event.joinURL {
                Button { NSWorkspace.shared.open(join) } label: {
                    Text("Join").font(.system(size: Theme.s(11), weight: .semibold)).foregroundStyle(.black)
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background(Theme.amber, in: .capsule)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 5)
        .background(isNext ? Theme.surface : .clear, in: .rect(cornerRadius: 8))
    }

    private var timeText: String {
        if event.isAllDay { return "All day" }
        let f = Date.FormatStyle(date: .omitted, time: .shortened)
        return "\(event.start.formatted(f)) – \(event.end.formatted(f))"
    }

    private var relative: String {
        let m = Int((event.start.timeIntervalSince(now) / 60).rounded(.up))
        return m < 60 ? "in \(m) min" : "in \(m / 60) h \(m % 60) min"
    }
}

extension Color {
    init?(hex: String?) {
        guard var s = hex?.trimmingCharacters(in: .whitespaces), s.hasPrefix("#"), s.count == 7 else { return nil }
        s.removeFirst()
        guard let v = UInt32(s, radix: 16) else { return nil }
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}
