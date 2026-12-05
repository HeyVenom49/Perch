import SwiftUI
import PerchUI

struct KitSheet: View {

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 24) {
                ForEach([("Primary", Ink.primary), ("Secondary", Ink.secondary), ("Tertiary", Ink.tertiary),
                         ("Decorative", Ink.decorative), ("Live", Ink.live)], id: \.0) { name, c in
                    VStack(alignment: .leading, spacing: 6) {
                        RoundedRectangle(cornerRadius: 6).fill(c).frame(width: 64, height: 28)
                        Text(name).ptype(.meta).foregroundStyle(Ink.secondary)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Tasks").ptype(.heading).foregroundStyle(Ink.primary)
                Text("Design sync").ptype(.itemTitle).foregroundStyle(Ink.primary)
                Text("Send invoice to Riya").ptype(.body).foregroundStyle(Ink.primary)
                Text("14:30 – 15:00").ptype(.meta).monospacedDigit().foregroundStyle(Ink.secondary)
                Text("25:00").ptype(.timer(34)).foregroundStyle(Ink.primary)
            }
            HStack(spacing: 18) {
                SectionTitle("Today")
                PillButton("Join", symbol: "video.fill", style: .prominent)
                PillButton("Snooze 5 min")
                TextButton("Plan my day", symbol: "sun.horizon")
                SegmentedText(options: ["Day", "Week"], selection: .constant("Day"))
            }
            VStack(alignment: .leading, spacing: 0) {
                TaskLine(TaskRowModel(title: "Send invoice to Riya", time: "11:00"))
                TaskLine(TaskRowModel(title: "Review Q4 plan", carried: true))
                TaskLine(TaskRowModel(title: "Water plants", done: true))
                PlaceholderRow(symbol: "plus", text: "Add task")
            }
            .frame(width: 320)
            HStack(spacing: 14) {
                ArtworkView(image: Samples.art, size: 84)
                ArtworkView(image: nil, size: 84)
            }
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Up next").ptype(.sectionTitle).foregroundStyle(Ink.secondary)
                    Text("3h 48m").ptype(.timer(20)).foregroundStyle(Ink.accentText)
                    Text("Glass tile, large").ptype(.meta).foregroundStyle(Ink.tertiary)
                }
                .frame(width: 150, height: 84, alignment: .topLeading).glass()
                Text("Small tile").ptype(.meta).foregroundStyle(Ink.secondary).glass(radius: 14)
                ProgressRing(done: 0, total: 0)
                ProgressRing(done: 2, total: 5)
                ProgressRing(done: 5, total: 5)
            }
        }
        .padding(28)
        .frame(width: 720, alignment: .leading)
        .background { SlateWash().clipShape(NotchPanelShape()) }
    }
}
