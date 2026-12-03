import SwiftUI
import PerchCore

struct FocusView: View {
    @Environment(FocusEngine.self) private var engine
    @ViewState private var minutes = 25
    @ViewState private var stopwatch = false

    var body: some View {
        @Bindable var engine = engine
        HStack(alignment: .center, spacing: 28) {
            VStack(alignment: .leading, spacing: 14) {
                Text(engine.isActive ? FocusEngine.format(engine.displaySeconds)
                                     : (stopwatch ? "00:00" : FocusEngine.format(TimeInterval(minutes * 60))))
                    .font(Theme.numeral(size: 56))
                    .foregroundStyle(engine.isRunning || engine.isFinished ? Theme.amber : Theme.text)
                    .contentTransition(.numericText())
                    .animation(.default, value: engine.displaySeconds)
                Text(statusLine).font(.system(size: Theme.s(12))).foregroundStyle(Theme.secondary)
                controls
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .leading, spacing: 16) {
                if !engine.isActive { setup }
                VStack(alignment: .leading, spacing: 8) {
                    Text("SOUND").font(.system(size: Theme.s(10), weight: .semibold)).tracking(1.2).foregroundStyle(Theme.secondary)
                    HStack(spacing: 6) {
                        Chip(label: "Off", selected: engine.sound == nil) { engine.sound = nil }
                        ForEach(NoiseGenerator.Sound.allCases, id: \.self) { s in
                            Chip(label: s.label, selected: engine.sound == s) { engine.sound = s }
                        }
                    }
                    HStack(spacing: 8) {
                        Image(systemName: "speaker.fill").font(.system(size: Theme.s(10))).foregroundStyle(Theme.secondary)
                        Slider(value: $engine.volume, in: 0...1).controlSize(.small).tint(Theme.amber).frame(width: 180)
                        Image(systemName: "speaker.wave.3.fill").font(.system(size: Theme.s(10))).foregroundStyle(Theme.secondary)
                    }
                }
            }
            .frame(width: 290, alignment: .leading)
        }
        .padding(.horizontal, 8)
        .frame(maxHeight: .infinity)
    }

    private var statusLine: String {
        if engine.isFinished { return "Session complete." }
        if engine.isPaused { return "Paused" }
        if engine.isRunning { return stopwatchActive ? "Counting up" : "Focusing" }
        return stopwatch ? "Stopwatch" : "\(minutes) minute session"
    }

    private var stopwatchActive: Bool { engine.timer?.mode == .stopwatch }

    @ViewBuilder private var controls: some View {
        HStack(spacing: 8) {
            if !engine.isActive {
                PrimaryButton(title: "Start", symbol: "play.fill") {
                    engine.start(stopwatch ? .stopwatch() : .countdown(minutes: minutes))
                }
            } else {
                if engine.isRunning {
                    SecondaryButton(title: "Pause", symbol: "pause.fill") { engine.pause() }
                } else if engine.isPaused {
                    PrimaryButton(title: "Resume", symbol: "play.fill") { engine.resume() }
                }
                if !stopwatchActive { SecondaryButton(title: "+5", symbol: nil) { engine.addFive() } }
                SecondaryButton(title: "Stop", symbol: "stop.fill") { engine.stop() }
            }
        }
    }

    private var setup: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("LENGTH").font(.system(size: Theme.s(10), weight: .semibold)).tracking(1.2).foregroundStyle(Theme.secondary)
            HStack(spacing: 6) {
                ForEach(FocusEngine.presets, id: \.self) { m in
                    Chip(label: "\(m)", selected: !stopwatch && minutes == m) { stopwatch = false; minutes = m }
                }
                Chip(label: "Stopwatch", selected: stopwatch) { stopwatch = true }
            }
            if !stopwatch {
                Stepper(value: $minutes, in: 1...180) {
                    Text("Custom: \(minutes) min").font(.system(size: Theme.s(12))).foregroundStyle(Theme.text)
                }
                .controlSize(.small)
            }
        }
    }
}

struct Chip: View {
    let label: String
    let selected: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(label).font(.system(size: Theme.s(11), weight: .medium))
                .padding(.horizontal, 9).padding(.vertical, 5)
                .foregroundStyle(selected ? Color.black : Theme.text)
                .background(selected ? Theme.amber : Theme.surface, in: .capsule)
                .overlay(Capsule().strokeBorder(selected ? .clear : Theme.hairline))
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
    }
}

struct PrimaryButton: View {
    let title: String
    let symbol: String?
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Label { Text(title) } icon: { if let symbol { Image(systemName: symbol) } }
                .font(.system(size: Theme.s(12), weight: .semibold))
                .padding(.horizontal, 14).padding(.vertical, 7)
                .foregroundStyle(.black)
                .background(Theme.amber, in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .keyboardShortcut(.defaultAction)
    }
}

struct SecondaryButton: View {
    let title: String
    let symbol: String?
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Label { Text(title) } icon: { if let symbol { Image(systemName: symbol) } }
                .font(.system(size: Theme.s(12), weight: .semibold))
                .padding(.horizontal, 12).padding(.vertical, 7)
                .foregroundStyle(Theme.text)
                .background(Theme.surface, in: .capsule)
                .overlay(Capsule().strokeBorder(Theme.hairline))
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
    }
}
