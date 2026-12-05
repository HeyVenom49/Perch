import Foundation

/// The kind words above the Clips grid. Shown only when there's more than one kind to tell apart.
public enum ClipFilter: CaseIterable, Sendable {
    case all, text, links, images, files

    public var label: String {
        switch self {
        case .all: "All"; case .text: "Text"; case .links: "Links"; case .images: "Images"; case .files: "Files"
        }
    }

    static func of(_ kind: ClipModel.Kind) -> ClipFilter {
        switch kind {
        case .text: .text
        case .link: .links
        case .image, .screenshot: .images
        case .file: .files
        }
    }

    public func matching(_ clips: [ClipModel]) -> [ClipModel] {
        self == .all ? clips : clips.filter { Self.of($0.kind) == self }
    }

    /// All plus each kind present, in a fixed order; nothing when the clips are all one kind.
    public static func available(_ clips: [ClipModel]) -> [ClipFilter] {
        let present = Set(clips.map { of($0.kind) })
        guard present.count > 1 else { return [] }
        return [.all] + allCases.filter { present.contains($0) }
    }
}
