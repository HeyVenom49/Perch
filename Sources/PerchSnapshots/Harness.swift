import SwiftUI
import AppKit
import PerchUI

/// Renders views to @2x PNGs and keeps a gallery index.
@MainActor final class Snapshots {
    let outDir: URL
    private(set) var entries: [(group: String, name: String, file: String, note: String)] = []
    init(outDir: URL) {
        self.outDir = outDir
        try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
    }

    /// Renders through AppKit (NSHostingView in an offscreen window), so real controls draw: toggles, pickers, fields.
    func renderWindow<V: View>(_ group: String, _ name: String, dark: Bool, _ view: V) {
        let host = NSHostingView(rootView: view)
        host.frame.size = host.fittingSize
        let w = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        w.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        w.contentView = host
        w.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { print("FAILED \(name)"); return }
        host.cacheDisplay(in: host.bounds, to: rep)
        let file = name.lowercased().replacingOccurrences(of: " ", with: "-") + ".png"
        try? rep.representation(using: .png, properties: [:])?.write(to: outDir.appendingPathComponent(file))
        entries.append((group, name, file, ""))
        print("rendered \(file) \(rep.pixelsWide)x\(rep.pixelsHigh)")
    }

    func render<V: View>(_ group: String, _ name: String, note: String = "", _ view: V) {
        let r = ImageRenderer(content: view.environment(\.colorScheme, .dark).environment(\.perchSnapshotMode, true))
        r.scale = 2
        guard let cg = r.cgImage,
              let png = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:]) else {
            print("FAILED \(name)"); return
        }
        let file = name.lowercased().replacingOccurrences(of: " ", with: "-") + ".png"
        try? png.write(to: outDir.appendingPathComponent(file))
        entries.append((group, name, file, note))
        print("rendered \(file) \(cg.width)x\(cg.height)")
    }

    func writeGallery(title: String) {
        var html = "<h2>\(title)</h2>\n<p class=\"subtitle\">Rendered by real SwiftUI from the PerchUI views with sample data.</p>\n"
        var group = ""
        for e in entries {
            if e.group != group { group = e.group; html += "<h3 style=\"margin-top:28px\">\(group)</h3>\n" }
            html += "<div class=\"section\"><p class=\"subtitle\" style=\"margin:6px 0\"><b>\(e.name)</b>\(e.note.isEmpty ? "" : " — \(e.note)")</p>"
            html += "<img src=\"/files/\(e.file)\" style=\"width:100%;border-radius:10px;display:block\"></div>\n"
        }
        try? html.write(to: outDir.appendingPathComponent("gallery.html"), atomically: true, encoding: .utf8)
    }
}

enum Samples {
    static let thumbs = "/System/Library/Desktop Pictures/.thumbnails/"
    static let wallpaper = NSImage(contentsOfFile: "/System/Library/Desktop Pictures/Mac Blue.heic")
    static let art = NSImage(contentsOfFile: thumbs + "Catalina Sunset.heic")
    /// A colourful made-up cover, to show the artwork tint.
    static let colourfulArt: NSImage = {
        let img = NSImage(size: NSSize(width: 400, height: 400))
        img.lockFocus()
        NSGradient(colors: [NSColor(red: 0.95, green: 0.35, blue: 0.45, alpha: 1), NSColor(red: 0.55, green: 0.15, blue: 0.55, alpha: 1)])!
            .draw(in: NSRect(x: 0, y: 0, width: 400, height: 400), angle: -60)
        NSColor(red: 1, green: 0.8, blue: 0.4, alpha: 0.9).setFill()
        NSBezierPath(ovalIn: NSRect(x: 120, y: 140, width: 160, height: 160)).fill()
        img.unlockFocus()
        return img
    }()
}

/// Desktop + menu bar + panel dropping out of the notch, for realistic context.
struct Stage<Panel: View>: View {
    var height: CGFloat
    var width: CGFloat = 1180
    @ViewBuilder var panel: Panel
    var body: some View {
        ZStack(alignment: .top) {
            if let w = Samples.wallpaper {
                Image(nsImage: w).resizable().aspectRatio(contentMode: .fill).frame(width: width, height: height).clipped()
            } else { Color.gray }
            HStack(spacing: 18) {
                Image(systemName: "apple.logo").font(.system(size: 13, weight: .semibold))
                Text("Safari").fontWeight(.bold); Text("File"); Text("Edit"); Text("View"); Text("History")
                Spacer()
                Image(systemName: "wifi"); Image(systemName: "battery.75percent"); Text("Fri 4 Dec  10:42")
            }
            .font(.system(size: 13)).foregroundStyle(.white)
            .padding(.horizontal, 16).frame(height: 32).background(.black.opacity(0.18))
            panel
        }
        .frame(width: width, height: height)
    }
}
