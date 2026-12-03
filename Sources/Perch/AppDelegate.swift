import AppKit
import SwiftUI

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var notch: NotchController!
    private var hotKey: HotKey?

    func applicationDidFinishLaunching(_ notification: Notification) {
        notch = NotchController { controller in
            NotchRootView().environment(controller)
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
