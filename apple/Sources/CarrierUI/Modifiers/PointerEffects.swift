import SwiftUI

/// Whether a piece answers the pointer being over it, with a fill or a lighter word and with a tooltip. On by default; a page that draws none (Settings › Terminal) turns it off
/// once, for everything it holds, with `.environment(\.pointerEffects, false)`: pressed, keyboard focus, selected and disabled stay, and the other pages keep theirs.
extension EnvironmentValues {
    @Entry public var pointerEffects = true
}

extension View {
    /// `onHover` for the state a piece draws under the pointer: it says "not over" wherever `\.pointerEffects` is off.
    public func onPointerOver(_ action: @escaping (Bool) -> Void) -> some View { modifier(PointerOver(action: action)) }

    /// `help` for the tooltip a piece shows: none wherever `\.pointerEffects` is off.
    public func tooltip(_ text: String) -> some View { modifier(Tooltip(text: text)) }
}

private struct PointerOver: ViewModifier {
    let action: (Bool) -> Void
    @Environment(\.pointerEffects) private var on

    func body(content: Content) -> some View { content.onHover { action($0 && on) } }
}

private struct Tooltip: ViewModifier {
    let text: String
    @Environment(\.pointerEffects) private var on

    func body(content: Content) -> some View { content.help(on ? text : "") }
}
