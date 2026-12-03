import AppKit
import SwiftUI
import PerchCore
import PerchUI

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
        var hasJoin = false
        if case .meeting(_, let url) = alert.kind { hasJoin = url != nil }
        let host = FirstMouseHostingView(rootView: AnyView(
            BannerView(title: alert.title, time: "\(alert.subjectTime.formatted(date: .omitted, time: .shortened))",
                       hasJoin: hasJoin, join: { [weak self] in self?.onJoin() }, dismiss: { [weak self] in self?.onDismiss() })
                .environment(\.colorScheme, .dark)))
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

