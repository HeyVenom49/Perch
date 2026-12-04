import AppKit
import ImageIO
import PerchCore

/// Watches the clipboard (changeCount every 0.5 s) and the screenshot folder (every 2 s).
/// History lives in memory only.
@MainActor @Observable final class ClipWatcher {
    private(set) var history = ClipHistory()
    /// Small previews made once at capture time (never decoded during view rendering).
    private(set) var thumbnails: [UUID: NSImage] = [:]
    var enabled: Bool {
        didSet {
            UserDefaults.standard.set(enabled, forKey: "clips.enabled")
            if enabled { start() } else { stop(); clear() }   // off means nothing is kept
        }
    }

    @ObservationIgnored private var pasteTimer: Timer?
    @ObservationIgnored private var shotTimer: Timer?
    @ObservationIgnored private var lastChange = NSPasteboard.general.changeCount
    @ObservationIgnored private var ownChange: Int?
    @ObservationIgnored private var seenShots = Set<URL>()
    @ObservationIgnored private var shotsSince = Date()

    init() {
        // Never chosen: existing setups keep Clips on (as before); a fresh setup waits for the welcome to ask.
        enabled = UserDefaults.standard.object(forKey: "clips.enabled") as? Bool
            ?? FileManager.default.fileExists(atPath: PlannerFile.defaultURL.path)
        if enabled { start() }
    }

    func clear() { history.clear(); thumbnails.removeAll() }
    func remove(_ id: UUID) { history.remove(id); thumbnails[id] = nil }

    /// Adds to history and builds the preview for the new item.
    private func record(_ content: Clip.Content, at date: Date, types: [String], isScreenshot: Bool = false) {
        guard history.add(content, at: date, pasteboardTypes: types, isScreenshot: isScreenshot),
              let clip = history.items.first else { return }
        let live = Set(history.items.map(\.id))
        thumbnails = thumbnails.filter { live.contains($0.key) }
        switch content {
        case .image(let d): thumbnails[clip.id] = Self.thumbnail(source: CGImageSourceCreateWithData(d as CFData, nil))
        case .file(let u) where isScreenshot: thumbnails[clip.id] = Self.thumbnail(source: CGImageSourceCreateWithURL(u as CFURL, nil))
        case .file(let u):
            let icon = NSWorkspace.shared.icon(forFile: u.path)
            icon.size = NSSize(width: 64, height: 64)
            thumbnails[clip.id] = icon
        default: break
        }
    }

    static func thumbnail(source: CGImageSource?) -> NSImage? {
        guard let source,
              let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceThumbnailMaxPixelSize: 320,
                  kCGImageSourceCreateThumbnailWithTransform: true,
              ] as CFDictionary) else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
    }

    /// Puts a clip back on the clipboard without re-capturing it.
    func copy(_ clip: Clip) {
        let pb = NSPasteboard.general
        pb.clearContents()
        switch clip.content {
        case .text(let s): pb.setString(s, forType: .string)
        case .link(let u): pb.writeObjects([u as NSURL]); pb.setString(u.absoluteString, forType: .string)
        case .image(let d): if let img = NSImage(data: d) { pb.writeObjects([img]) }
        case .file(let u): pb.writeObjects([u as NSURL])
        }
        ownChange = pb.changeCount
        lastChange = pb.changeCount
    }

    // MARK: Watching

    private func start() {
        lastChange = NSPasteboard.general.changeCount
        shotsSince = Date()
        // Everything already in the folder is old: remember it so each scan only looks at new names.
        seenShots = Set((try? FileManager.default.contentsOfDirectory(at: Self.screenshotFolder,
                                                                     includingPropertiesForKeys: nil)) ?? [])
        let p = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.pollPasteboard() } }
        p.tolerance = 0.2
        RunLoop.main.add(p, forMode: .common)
        pasteTimer = p
        let s = Timer(timeInterval: 2, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.scanScreenshots() } }
        s.tolerance = 0.5
        RunLoop.main.add(s, forMode: .common)
        shotTimer = s
    }

    private func stop() {
        pasteTimer?.invalidate(); pasteTimer = nil
        shotTimer?.invalidate(); shotTimer = nil
    }

    private func pollPasteboard() {
        let pb = NSPasteboard.general
        guard pb.changeCount != lastChange else { return }
        lastChange = pb.changeCount
        if ownChange == pb.changeCount { return }
        let types = (pb.types ?? []).map(\.rawValue)
        // Check for password-manager markers before reading any content at all.
        guard Set(types).isDisjoint(with: ClipHistory.blockedTypes) else { return }
        let text = pb.string(forType: .string)
        let hasImage = pb.availableType(from: [.png, .tiff]) != nil
        let content: Clip.Content?
        if let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
           let file = urls.first {
            content = .file(file)
        } else if let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  !(hasImage && Self.isSingleURL(text)) {
            // Text wins (Office/Keynote copies carry both text and a picture of it),
            // except an image copied from a browser, which also carries its URL.
            content = .text(text)
        } else if hasImage, let img = NSImage(pasteboard: pb), let png = img.pngData(maxDimension: 1600) {
            content = .image(png)
        } else {
            content = nil
        }
        if let content { record(content, at: Date(), types: types) }
    }

    static func isSingleURL(_ s: String) -> Bool {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return !t.contains(where: \.isWhitespace) && (t.hasPrefix("http://") || t.hasPrefix("https://"))
    }

    static var screenshotFolder: URL {
        let raw = UserDefaults(suiteName: "com.apple.screencapture")?.string(forKey: "location")
        if let raw, !raw.isEmpty {
            return URL(fileURLWithPath: (raw as NSString).expandingTildeInPath, isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop", isDirectory: true)
    }

    private func scanScreenshots() {
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(at: Self.screenshotFolder,
                                                      includingPropertiesForKeys: [.creationDateKey],
                                                      options: [.skipsHiddenFiles]) else { return }
        for url in items where !seenShots.contains(url) {
            guard let created = try? url.resourceValues(forKeys: [.creationDateKey]).creationDate,
                  created >= shotsSince else { continue }
            seenShots.insert(url)
            if Self.isScreenCapture(url) || Self.looksLikeScreenshotName(url) {
                record(.file(url), at: created, types: [], isScreenshot: true)
            }
        }
    }

    /// Fallback for files the system names "Screenshot …" / "Screen Recording …" (English names).
    static func looksLikeScreenshotName(_ url: URL) -> Bool {
        let n = url.lastPathComponent
        return ["Screenshot", "Screen Shot", "Screen Recording"].contains { n.hasPrefix($0) }
            && ["png", "jpg", "heic", "mov", "tiff", "pdf"].contains(url.pathExtension.lowercased())
    }

    /// screencapture tags its files with this extended attribute immediately (Spotlight may lag).
    static func isScreenCapture(_ url: URL) -> Bool {
        let name = "com.apple.metadata:kMDItemIsScreenCapture"
        return url.withUnsafeFileSystemRepresentation { path in
            guard let path else { return false }
            return getxattr(path, name, nil, 0, 0, 0) > 0
        }
    }
}

extension NSImage {
    /// PNG data, downscaled so the longest side is at most `maxDimension` pixels.
    func pngData(maxDimension: CGFloat) -> Data? {
        guard let cg = cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let scale = min(1, maxDimension / CGFloat(max(cg.width, cg.height)))
        let w = Int(CGFloat(cg.width) * scale), h = Int(CGFloat(cg.height) * scale)
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let scaled = ctx.makeImage() else { return nil }
        return NSBitmapImageRep(cgImage: scaled).representation(using: .png, properties: [:])
    }
}
