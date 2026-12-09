import SwiftUI

/// Opens the per-app volume list: sliders icon with how many apps are making sound.
struct AppVolumeButton: View {
    let count: Int
    let open: Bool
    let tint: Color
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: "slider.horizontal.3").font(.system(size: 13, weight: .medium))
                .foregroundStyle(open ? tint : Ink.secondary)
                .frame(width: 26, height: 22)
                .overlay(alignment: .topTrailing) {
                    Text("\(count)").font(.system(size: 8, weight: .bold)).monospacedDigit()
                        .foregroundStyle(.black)
                        .padding(.horizontal, 3).frame(minWidth: 12, minHeight: 12)
                        .background(open ? tint : Ink.secondary, in: .capsule)
                        .offset(x: 5, y: -4)
                }
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help("Volume of each app")
        .accessibilityLabel(open ? "Hide app volumes" : "App volumes, \(count) playing")
    }
}

/// The apps making sound, each with its own level. At most four rows show; more scroll.
struct AppVolumeCard: View {
    let apps: [AppVolumeModel]
    let tint: Color
    let set: (String, Double) -> Void
    let toggleMute: (String) -> Void
    static let rowHeight: CGFloat = 30

    var body: some View {
        let rows = VStack(spacing: 0) {
            ForEach(apps) { app in AppVolumeRow(app: app, tint: tint, set: set, toggleMute: toggleMute) }
        }
        Group {
            if apps.count > 4 {
                ScrollView(.vertical) { rows }.frame(height: Self.rowHeight * 4).scrollIndicators(.automatic)
            } else {
                rows
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 6)
        // Solid, so the controls under it don't show through while it's open.
        .background(Color(white: 0.12).opacity(0.97), in: .rect(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Ink.hairline))
        .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
    }
}

struct AppVolumeRow: View {
    let app: AppVolumeModel
    let tint: Color
    let set: (String, Double) -> Void
    let toggleMute: (String) -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button { toggleMute(app.id) } label: {
                Group {
                    if let icon = app.icon { Image(nsImage: icon).resizable() } else {
                        Image(systemName: "app.fill").resizable().foregroundStyle(Ink.tertiary)
                    }
                }
                .frame(width: 22, height: 22)
                .opacity(app.muted ? 0.4 : 1)
                .overlay(alignment: .bottomTrailing) {
                    if app.muted {
                        Image(systemName: "speaker.slash.fill").font(.system(size: 8, weight: .bold)).foregroundStyle(Ink.primary)
                            .padding(2).background(.black.opacity(0.7), in: .circle).offset(x: 3, y: 3)
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .disabled(app.unavailable)
            .help(app.muted ? "Unmute \(app.name)" : "Mute \(app.name)")
            .accessibilityLabel(app.muted ? "Unmute \(app.name)" : "Mute \(app.name)")

            Text(app.name).ptype(.meta).foregroundStyle(app.muted ? Ink.tertiary : Ink.primary).lineLimit(1)
                .frame(width: 92, alignment: .leading)
            if app.unavailable {
                Text("Needs audio capture — Settings → Music").ptype(.meta).foregroundStyle(Ink.tertiary)
                    .lineLimit(1).minimumScaleFactor(0.85).frame(maxWidth: .infinity, alignment: .leading)
                // Back to full volume: the app is left alone again (and touching it later retries).
                Button("Reset") { set(app.id, 1) }
                    .buttonStyle(.plain).ptype(.meta).foregroundStyle(Ink.secondary)
                    .help("Play \(app.name) at full volume")
            } else {
                VolumeBar(value: app.muted ? 0 : app.level, tint: app.muted ? Ink.tertiary : tint) { set(app.id, $0) }
                    .accessibilityLabel("\(app.name) volume")
                Text(app.muted ? "Muted" : "\(Int((app.level * 100).rounded()))%")
                    .ptype(.meta).monospacedDigit().foregroundStyle(Ink.tertiary)
                    .frame(width: 42, alignment: .trailing)
            }
        }
        .frame(height: AppVolumeCard.rowHeight)
    }
}
