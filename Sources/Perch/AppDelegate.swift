import AppKit
import SwiftUI
import PerchCore

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var notch: NotchController!
    private var hotKey: HotKey?
    private var focus: FocusEngine!
    private let store = PlannerStore(file: PlannerFile(url: PlannerFile.defaultURL))

    func applicationDidFinishLaunching(_ notification: Notification) {
        let store = store
        var engine: FocusEngine!
        notch = NotchController { controller in
            engine = FocusEngine(store: store, controller: controller)
            return NotchRootView().environment(controller).environment(store).environment(engine)
        }
        focus = engine
        NotificationCenter.default.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.store.dayToken += 1 }
        }
        hotKey = HotKey(keyCode: HotKey.optionN.keyCode, modifiers: HotKey.optionN.modifiers) { [weak self] in
            self?.notch.toggle()
        }
        buildStatusItem()
    }

    private func buildStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "moon.stars", accessibilityDescription: "Perch")
        let menu = NSMenu()
        let open = NSMenuItem(title: "Open Perch", action: #selector(openPanel), keyEquivalent: "n")
        open.keyEquivalentModifierMask = [.option]
        open.target = self
        menu.addItem(open)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Perch", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu
    }

    @objc private func openPanel() { notch.open() }
}
