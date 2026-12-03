import SwiftUI
import AppKit
import UniformTypeIdentifiers
import PerchCore

struct ClipsView: View {
    @Environment(ClipWatcher.self) private var clips
    @Environment(PlannerStore.self) private var store
    @ViewState private var toast: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("RECENT").font(.system(size: Theme.s(10), weight: .semibold)).tracking(1.2).foregroundStyle(Theme.secondary)
                Spacer()
                if !clips.enabled {
                    Text("Clips are off").font(.system(size: Theme.s(11))).foregroundStyle(Theme.secondary)
                    SecondaryButton(title: "Turn on", symbol: nil) { clips.enabled = true }
                } else if !clips.history.items.isEmpty {
                    Button("Clear all") { clips.clear() }.buttonStyle(.plain)
                        .font(.system(size: Theme.s(11), weight: .semibold)).foregroundStyle(Theme.secondary)
                }
            }
            if clips.history.items.isEmpty {
                Text("Copy something or take a screenshot. It shows up here. Click to copy it again, or drag it into any app.")
                    .font(.system(size: Theme.s(12))).foregroundStyle(Theme.secondary.opacity(0.8))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else {
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 10) {
                        ForEach(clips.history.items) { clip in
                            ClipCard(clip: clip)
                                .onTapGesture { clips.copy(clip); flash("Copied") }
                                .onDrag { provider(for: clip) }
                                .contextMenu { menu(for: clip) }
                        }
                    }
                    .padding(.vertical, 2)
                }
                .scrollIndicators(.never)
                Spacer(minLength: 0)
            }
        }
        .overlay(alignment: .bottom) {
            if let toast {
                Text(toast).font(.system(size: Theme.s(11), weight: .semibold)).foregroundStyle(.black)
                    .padding(.horizontal, 10).padding(.vertical, 5).background(Theme.amber, in: .capsule)
                    .transition(.opacity)
            }
        }
    }

    private func flash(_ s: String) {
        withAnimation { toast = s }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { withAnimation { toast = nil } }
    }

    private func provider(for clip: Clip) -> NSItemProvider {
        switch clip.content {
        case .text(let s): return NSItemProvider(object: s as NSString)
        case .link(let u): return NSItemProvider(object: u as NSURL)
        case .image(let d):
            let p = NSItemProvider()
            // @Sendable: the drag system calls this off the main thread.
            p.registerDataRepresentation(forTypeIdentifier: UTType.png.identifier, visibility: .all) { @Sendable done in
                done(d, nil); return nil
            }
            return p
        case .file(let u): return NSItemProvider(contentsOf: u) ?? NSItemProvider(object: u as NSURL)
        }
    }

    @ViewBuilder private func menu(for clip: Clip) -> some View {
        Button("Copy") { clips.copy(clip); flash("Copied") }
        if attachment(for: clip) != nil {
            Menu("Attach to task") {
                let open = store.todayTasks().filter { !$0.isDone } + store.inboxTasks()
                if open.isEmpty { Text("No open tasks") }
                ForEach(open) { t in
                    Button(t.title) {
                        if let a = attachment(for: clip) {
                            store.updateTask(t.id) { $0.attachments.append(a) }
                            flash("Attached")
                        }
                    }
                }
            }
        }
        if let title = taskTitle(for: clip) {
            Button("Make task") {
                if let t = store.addTask(title: title, day: store.today) {
                    if case .link = clip.content, let a = attachment(for: clip) {
                        store.updateTask(t.id) { $0.attachments.append(a) }
                    }
                    flash("Added to Today")
                }
            }
        }
        Divider()
        Button("Remove", role: .destructive) { clips.remove(clip.id) }
    }

    private func taskTitle(for clip: Clip) -> String? {
        switch clip.content {
        case .text(let s): return TaskQueries.normalizedTitle(String(s.prefix(200)))
        case .link(let u): return u.host().map { "Read \($0)\(u.path.count > 1 ? u.path : "")" }
        default: return nil
        }
    }

    /// Links and files attach directly; images are saved into Perch's attachments folder first.
    private func attachment(for clip: Clip) -> Attachment? {
        switch clip.content {
        case .link(let u): return Attachment(kind: .link, url: u, title: u.host() ?? u.absoluteString)
        case .file(let u):
            let bm = try? u.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
            return Attachment(kind: .file, url: u, title: u.lastPathComponent, bookmark: bm)
        case .image(let d):
            let dir = PlannerFile.defaultURL.deletingLastPathComponent().appendingPathComponent("attachments", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let url = dir.appendingPathComponent("clip-\(clip.id.uuidString.prefix(8)).png")
            if !FileManager.default.fileExists(atPath: url.path) { try? d.write(to: url) }
            return Attachment(kind: .file, url: url, title: "Image \(clip.capturedAt.formatted(date: .omitted, time: .shortened))")
        case .text: return nil
        }
    }
}

struct ClipCard: View {
    let clip: Clip
    @Environment(ClipWatcher.self) private var clips
    @ViewState private var hovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            preview
                .frame(width: 128, height: 84)
                .clipShape(.rect(cornerRadius: 8))
            HStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: Theme.s(9)))
                Text(label).lineLimit(1)
                Spacer(minLength: 0)
                Text(clip.capturedAt, format: .relative(presentation: .numeric, unitsStyle: .narrow))
            }
            .font(.system(size: Theme.s(10)))
            .foregroundStyle(Theme.secondary)
            .frame(width: 128)
        }
        .padding(6)
        .background(hovering ? Theme.surface : Color.clear, in: .rect(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(hovering ? Theme.amber.opacity(0.4) : Theme.hairline))
        .onHover { hovering = $0 }
        .contentShape(.rect)
    }

    @ViewBuilder private var preview: some View {
        switch clip.content {
        case .text(let s):
            Text(s).font(.system(size: Theme.s(11))).foregroundStyle(Theme.text).lineLimit(5)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(8).background(Theme.surface)
        case .link(let u):
            VStack(alignment: .leading, spacing: 4) {
                Image(systemName: "link").foregroundStyle(Theme.amber)
                Text(u.host() ?? u.absoluteString).font(.system(size: Theme.s(12), weight: .semibold)).foregroundStyle(Theme.text)
                Text(u.path).font(.system(size: Theme.s(10))).foregroundStyle(Theme.secondary).lineLimit(2)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(8).background(Theme.surface)
        case .image, .file:
            if let thumb = clips.thumbnails[clip.id] {
                if case .file = clip.content, !clip.isScreenshot {
                    Image(nsImage: thumb).resizable().aspectRatio(contentMode: .fit)
                        .padding(14).frame(maxWidth: .infinity, maxHeight: .infinity).background(Theme.surface)
                } else {
                    Image(nsImage: thumb).resizable().aspectRatio(contentMode: .fill)
                }
            } else {
                Image(systemName: "photo").foregroundStyle(Theme.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity).background(Theme.surface)
            }
        }
    }

    private var icon: String {
        switch clip.content {
        case .text: "text.alignleft"
        case .link: "link"
        case .image: "photo"
        case .file: clip.isScreenshot ? "camera.viewfinder" : "doc"
        }
    }

    private var label: String {
        switch clip.content {
        case .text: "Text"
        case .link: "Link"
        case .image: "Image"
        case .file(let u): clip.isScreenshot ? "Screenshot" : u.lastPathComponent
        }
    }
}
