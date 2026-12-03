import AppKit
import SwiftUI
import PerchCore

/// Small meeting banner shown at the top of a screen while a full-screen app is in front.
@MainActor final class BannerPanel {
    var onJoin: () -> Void = {}
    var onDismiss: () -> Void = {}
    private var panel: NSPanel?
    private var hideWork: DispatchWorkItem?

    static let size = CGSize(width: 380, height: 64)

    func show(_ alert: PerchAlert, on screen: NSScreen) {
        let p = panel ?? makePanel()
        panel = p
        let host = FirstMouseHostingView(rootView: AnyView(BannerView(alert: alert, onJoin: { [weak self] in self?.onJoin() },
                                                                      onDismiss: { [weak self] in self?.onDismiss() })))
        host.sizingOptions = []
        p.contentView = host
        let frame = CGRect(x: screen.frame.midX - Self.size.width / 2, y: screen.frame.maxY - Self.size.height - 10,
                           width: Self.size.width, height: Self.size.height)
        p.setFrame(frame, display: true)
        p.orderFrontRegardless()
        hideWork?.cancel()
        let work = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.onDismiss() } }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 30, execute: work)
    }

    func hide() {
        hideWork?.cancel()
        panel?.orderOut(nil)
    }

    private func makePanel() -> NSPanel {
        let p = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.level = .statusBar
        p.backgroundColor = .clear
        p.isOpaque = false
        p.hasShadow = true
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        return p
    }
}

private struct BannerView: View {
    let alert: PerchAlert
    let onJoin: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "calendar").font(.system(size: 16, weight: .semibold)).foregroundStyle(Theme.amber)
            VStack(alignment: .leading, spacing: 2) {
                Text(alert.title).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.text).lineLimit(1)
                Text(alert.subjectTime.formatted(date: .omitted, time: .shortened))
                    .font(Theme.numeral(size: 11)).foregroundStyle(Theme.secondary)
            }
            Spacer()
            if case .meeting(_, let url) = alert.kind, url != nil {
                PrimaryButton(title: "Join", symbol: nil, action: onJoin)
            }
            SecondaryButton(title: "Dismiss", symbol: nil, action: onDismiss)
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black, in: .rect(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.hairline))
        .preferredColorScheme(.dark)
    }
}
