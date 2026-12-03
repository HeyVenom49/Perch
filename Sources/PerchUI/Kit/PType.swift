import SwiftUI

/// Text size setting (Small / Default / Large), applied by scaling the type scale.
public struct PerchTextScaleKey: EnvironmentKey { public static let defaultValue: CGFloat = 1 }
public extension EnvironmentValues {
    var perchTextScale: CGFloat {
        get { self[PerchTextScaleKey.self] }
        set { self[PerchTextScaleKey.self] = newValue }
    }
}

/// The type scale. Every text in Perch uses one of these.
public enum PType {
    case sectionTitle, itemTitle, body, meta, heading, button, timer(CGFloat)

    public func font(_ scale: CGFloat) -> Font {
        switch self {
        case .sectionTitle: .system(size: 12 * scale, weight: .semibold)
        case .itemTitle: .system(size: 13 * scale, weight: .semibold)
        case .body: .system(size: 13 * scale)
        case .meta: .system(size: 12 * scale)
        case .heading: .system(size: 15 * scale, weight: .semibold)
        case .button: .system(size: 12 * scale, weight: .medium)
        case .timer(let size): .system(size: size * scale, weight: .semibold, design: .rounded).monospacedDigit()
        }
    }
}

struct PTypeModifier: ViewModifier {
    let type: PType
    @Environment(\.perchTextScale) private var scale
    func body(content: Content) -> some View { content.font(type.font(scale)) }
}

public extension View {
    func ptype(_ type: PType) -> some View { modifier(PTypeModifier(type: type)) }
}

/// SwiftUI's `@State` is a macro in the macOS 27 SDK (Xcode-only plugin); the property wrapper
/// is still usable through a typealias.
typealias ViewState<Value> = SwiftUI.State<Value>
