import SwiftUI

/// A feature you can switch on during the welcome; turning it on is when its permission is asked.
public struct WelcomeFeature: Identifiable, Equatable, Sendable {
    public var id: String
    public var title: String
    public var reason: String
    public var symbol: String
    public var isOn: Bool
    public init(id: String, title: String, reason: String, symbol: String, isOn: Bool) {
        self.id = id; self.title = title; self.reason = reason; self.symbol = symbol; self.isOn = isOn
    }
}

public struct WelcomeActions {
    public var next: () -> Void = {}
    public var back: () -> Void = {}
    public var finish: () -> Void = {}
    public var toggle: (String) -> Void = { _ in }
    public init() {}
}

/// The first-run welcome, shown inside the open notch panel. Steps 0…3.
public struct WelcomeView: View {
    let step: Int
    let features: [WelcomeFeature]
    let actions: WelcomeActions
    public init(step: Int, features: [WelcomeFeature], actions: WelcomeActions = WelcomeActions()) {
        self.step = step; self.features = features; self.actions = actions
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Group {
                switch step {
                case 0: meet
                case 1: openIt
                case 2: choose
                default: allSet
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    ForEach(0..<4, id: \.self) { i in
                        Capsule().fill(i == step ? Ink.primary : Ink.hairline).frame(width: i == step ? 18 : 6, height: 6)
                    }
                }
                .accessibilityLabel("Step \(step + 1) of 4")
                Spacer()
                if step > 0 && step < 3 { TextButton("Back", action: actions.back) }
                if step < 3 {
                    PillButton(step == 2 ? "Continue" : "Next", style: .prominent, action: actions.next)
                } else {
                    PillButton("Start using Perch", style: .prominent, action: actions.finish)
                }
            }
        }
    }

    private var meet: some View {
        HStack(alignment: .center, spacing: 34) {
            BirdShape().fill(Ink.primary).frame(width: 150, height: 120)
            VStack(alignment: .leading, spacing: 10) {
                Text("Meet Perch").font(.system(size: 28, weight: .semibold)).foregroundStyle(Ink.primary)
                Text("Your day lives in the notch: what's next on your calendar, today's tasks, a focus timer, what's playing, and a shelf for files.")
                    .ptype(.body).foregroundStyle(Ink.secondary).fixedSize(horizontal: false, vertical: true).frame(maxWidth: 380, alignment: .leading)
                Text("Everything stays on this Mac.").ptype(.meta).foregroundStyle(Ink.tertiary)
            }
        }
        .frame(maxHeight: .infinity)
    }

    private var openIt: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Open it your way").font(.system(size: 22, weight: .semibold)).foregroundStyle(Ink.primary)
            HStack(alignment: .top, spacing: 28) {
                Way(symbol: "cursorarrow", title: "Rest the pointer", detail: "on the notch for a moment. It closes when you move away.")
                Way(symbol: "cursorarrow.click", title: "Click the notch", detail: "to open it and start typing straight away.")
                Way(symbol: "keyboard", title: "Press ⌥N", detail: "from any app. Press it again, or Esc, to close.")
            }
            Text("On your other display, the black notch at the top works the same way.").ptype(.meta).foregroundStyle(Ink.tertiary)
        }
    }

    private var choose: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Choose what Perch shows").font(.system(size: 22, weight: .semibold)).foregroundStyle(Ink.primary)
            Text("Each one asks macOS for permission only when you turn it on. You can change these later in Settings.")
                .ptype(.meta).foregroundStyle(Ink.secondary)
            VStack(spacing: 2) {
                ForEach(features) { f in
                    HStack(spacing: 12) {
                        Image(systemName: f.symbol).font(.system(size: 13)).foregroundStyle(Ink.secondary).frame(width: 20)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(f.title).ptype(.itemTitle).foregroundStyle(Ink.primary)
                            Text(f.reason).ptype(.meta).foregroundStyle(Ink.tertiary).lineLimit(1)
                        }
                        Spacer(minLength: 8)
                        PillSwitch(isOn: f.isOn) { actions.toggle(f.id) }
                    }
                    .frame(height: 40)
                }
            }
        }
    }

    private var allSet: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("You're all set").font(.system(size: 22, weight: .semibold)).foregroundStyle(Ink.primary)
            Text("A few things worth knowing:").ptype(.body).foregroundStyle(Ink.secondary)
            VStack(alignment: .leading, spacing: 10) {
                Tip(keys: "⌥N", text: "Open or close Perch from anywhere")
                Tip(keys: "⌘1 … ⌘8", text: "Jump to Home, Today, Up next, Music & Focus, Notes, Clips, Shelf, Insights")
                Tip(keys: "Esc", text: "Back to Home, then close")
                Tip(keys: "⌘↩", text: "In Notes, turn the current line into a task")
                Tip(keys: "Drop", text: "Drag files onto the notch to keep them on the Shelf")
            }
        }
    }
}

private struct Way: View {
    let symbol: String, title: String, detail: String
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: symbol).font(.system(size: 22, weight: .light)).foregroundStyle(Ink.primary).frame(height: 28)
            Text(title).ptype(.itemTitle).foregroundStyle(Ink.primary)
            Text(detail).ptype(.meta).foregroundStyle(Ink.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .frame(width: 190, alignment: .leading)
    }
}

private struct Tip: View {
    let keys: String, text: String
    var body: some View {
        HStack(spacing: 14) {
            Text(keys).ptype(.button).monospacedDigit().foregroundStyle(Ink.primary)
                .padding(.horizontal, 8).frame(width: 96, height: 24).background(Ink.fill, in: .rect(cornerRadius: 6))
            Text(text).ptype(.body).foregroundStyle(Ink.secondary)
        }
    }
}

/// A switch drawn in the kit (renders identically in snapshots and the app).
public struct PillSwitch: View {
    let isOn: Bool
    let action: () -> Void
    public init(isOn: Bool, action: @escaping () -> Void) { self.isOn = isOn; self.action = action }
    public var body: some View {
        Button(action: action) {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule().fill(isOn ? Color.white : Ink.fill).frame(width: 38, height: 22)
                    .overlay(Capsule().strokeBorder(isOn ? .clear : Ink.hairline))
                Circle().fill(isOn ? Color.black : Ink.secondary).frame(width: 16, height: 16).padding(3)
            }
            .animation(.spring(response: 0.25, dampingFraction: 0.8), value: isOn)
        }
        .buttonStyle(.plain)
        .accessibilityValue(isOn ? "On" : "Off")
    }
}
