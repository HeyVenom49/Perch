import SwiftUI
import AppKit

let args = Array(CommandLine.arguments.dropFirst())
if args.first == "--iconset", args.count > 1 {
    MainActor.assumeIsolated { _ = NSApplication.shared; writeIconset(to: URL(fileURLWithPath: args[1])) }
    exit(0)
}
let out = URL(fileURLWithPath: args.first ?? "build/snapshots")
MainActor.assumeIsolated {
    _ = NSApplication.shared
    let s = Snapshots(outDir: out)
    s.render("Design kit", "Kit", note: "colours, type, buttons, rows, artwork", KitSheet())
    renderAllScreens(into: s)
    s.writeGallery(title: "Perch redesign")
}
