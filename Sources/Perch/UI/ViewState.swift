import SwiftUI

/// In the macOS 27 SDK `@State` resolves to a SwiftUI macro whose plugin ships only with Xcode.
/// Referring to the property wrapper through a typealias bypasses the macro and builds with
/// Command Line Tools. Use `@ViewState` everywhere instead of `@State`.
typealias ViewState<Value> = SwiftUI.State<Value>
