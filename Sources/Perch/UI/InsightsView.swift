import SwiftUI
import PerchCore

struct InsightsView: View {
    @Environment(PlannerStore.self) private var store

    var body: some View {
        let s = Insights.summary(tasks: store.data.tasks, sessions: store.data.focusSessions, now: store.currentDate)
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Tile(value: "\(s.completedToday)", label: "done today")
                Tile(value: "\(s.completedThisWeek)", label: "done this week")
                Tile(value: Self.duration(minutes: s.focusThisWeekMinutes), label: "focus this week")
                Tile(value: "\(s.streakDays)", label: s.streakDays == 1 ? "day streak" : "day streak", highlight: s.streakDays >= 3)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("LAST 7 DAYS").font(.system(size: Theme.s(10), weight: .semibold)).tracking(1.2).foregroundStyle(Theme.secondary)
                let maxCount = max(1, s.dailyCompleted.map(\.count).max() ?? 1)
                HStack(alignment: .bottom, spacing: 10) {
                    ForEach(s.dailyCompleted, id: \.day) { d in
                        VStack(spacing: 4) {
                            Text(d.count > 0 ? "\(d.count)" : "").font(Theme.numeral(size: 10)).foregroundStyle(Theme.secondary)
                            RoundedRectangle(cornerRadius: 4)
                                .fill(d.day == store.today ? Theme.amber : Theme.amber.opacity(0.35))
                                .frame(height: max(3, 70 * CGFloat(d.count) / CGFloat(maxCount)))
                            Text(d.day.startDate().formatted(.dateTime.weekday(.narrow)))
                                .font(.system(size: Theme.s(10))).foregroundStyle(d.day == store.today ? Theme.text : Theme.secondary)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: 100, alignment: .bottom)
            }
            Text(s.bestHours.map { "You focus best \($0.lowerBound):00–\($0.upperBound + 1):00." }
                 ?? "Run a few focus sessions and Perch will spot your best hours.")
                .font(.system(size: Theme.s(12))).foregroundStyle(Theme.secondary)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 6)
    }

    static func duration(minutes: Int) -> String {
        minutes >= 60 ? "\(minutes / 60)h \(minutes % 60)m" : "\(minutes)m"
    }
}

private struct Tile: View {
    let value: String
    let label: String
    var highlight = false
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(Theme.numeral(size: 24)).foregroundStyle(highlight ? Theme.amber : Theme.text)
            Text(label).font(.system(size: Theme.s(10))).foregroundStyle(Theme.secondary)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface, in: .rect(cornerRadius: 10))
    }
}
