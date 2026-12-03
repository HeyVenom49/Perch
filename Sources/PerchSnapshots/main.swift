import SwiftUI
import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "build/snapshots")
MainActor.assumeIsolated {
    _ = NSApplication.shared
    let s = Snapshots(outDir: out)
    s.render("Design kit", "Kit", note: "colours, type, buttons, rows, artwork", KitSheet())
    renderAllScreens(into: s)
    s.writeGallery(title: "Perch redesign")
}
