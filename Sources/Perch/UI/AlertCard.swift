import SwiftUI
import PerchCore

/// The live alert pinned at the top of the open panel.
struct AlertCard: View {
    @Environment(AlertCenter.self) private var alerts
    let alert: PerchAlert

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: isMeeting ? "calendar.badge.clock" : "bell.fill")
                .font(.system(size: Theme.s(16), weight: .semibold)).foregroundStyle(Theme.amber)
                .symbolEffect(.pulse, options: .repeat(3))
            VStack(alignment: .leading, spacing: 2) {
                Text(alert.title).font(.system(size: Theme.s(13), weight: .semibold)).foregroundStyle(Theme.text).lineLimit(1)
                TimelineView(.periodic(from: .now, by: 15)) { ctx in
                    Text(subtitle(now: ctx.date)).font(.system(size: Theme.s(11))).foregroundStyle(Theme.secondary)
                }
            }
            Spacer()
            if isMeeting {
                if hasJoin { PrimaryButton(title: "Join", symbol: "video.fill") { alerts.join() } }
                SecondaryButton(title: "Snooze 5", symbol: nil) { alerts.snooze(minutes: 5) }
            } else {
                PrimaryButton(title: "Done", symbol: "checkmark") { alerts.markDone() }
                SecondaryButton(title: "Snooze 10", symbol: nil) { alerts.snooze(minutes: 10) }
            }
            Button { alerts.dismiss() } label: {
                Image(systemName: "xmark").font(.system(size: Theme.s(11), weight: .semibold)).foregroundStyle(Theme.secondary)
                    .frame(width: 24, height: 24).contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .padding(10)
        .background(Theme.amber.opacity(0.10), in: .rect(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.amber.opacity(0.35)))
    }

    private var isMeeting: Bool { if case .meeting = alert.kind { return true }; return false }
    private var hasJoin: Bool { if case .meeting(_, let url) = alert.kind { return url != nil }; return false }

    private func subtitle(now: Date) -> String {
        let time = alert.subjectTime.formatted(date: .omitted, time: .shortened)
        let mins = Int((alert.subjectTime.timeIntervalSince(now) / 60).rounded(.up))
        if mins > 0 { return "in \(mins) min · \(time)" }
        if mins == 0 { return "now · \(time)" }
        return isMeeting ? "started \(-mins) min ago · \(time)" : "due \(time)"
    }
}
