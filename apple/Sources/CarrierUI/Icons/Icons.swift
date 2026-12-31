import CarrierCore
import Observation
import SwiftUI

extension Font.Weight {
    /// The font weight an SF Symbol takes for a stroke of `weight` in the grid of the SVGs.
    public init(strokeWeight weight: Double) {
        self = [Font.Weight.thin, .light, .regular, .medium, .semibold, .bold, .heavy][IconWeight.symbolStep(weight)]
    }
}

extension Label where Title == Text, Icon == Image {
    /// A title and an icon for what the system draws: the item of a menu and of the window's toolbar. Its image stays an SF Symbol whatever the set is (an item
    /// whose icon is a view of ours would lose it, or sit badly in the toolbar).
    public init<S: StringProtocol>(_ title: S, systemIcon: AppIcon) {
        self.init(title, systemImage: systemIcon.systemSymbolName)
    }
}

/// An icon of the interface in the set the person chose, at `size` points (scaled by the person's text size), in the color of its text. The icons the system
/// draws keep SF Symbols whatever the set is; this is for the app's own. `bold` is for a small white mark on a color (a state's check), where the weight the
/// person chose would be too thin to read: a stroke three quarters thicker.
public struct Glyph: View {
    let icon: AppIcon
    var size: CGFloat = 14
    var bold = false
    @Environment(\.textScale) private var textScale
    @Environment(\.pieceTheme) private var theme
    /// What VoiceOver says of an icon that is a state on its own (a tick that says "Pasted"); an icon beside words is decoration and says nothing.
    var label: String?

    public init(_ icon: AppIcon, size: CGFloat = 14, bold: Bool = false, label: String? = nil) {
        self.icon = icon
        self.size = size
        self.bold = bold
        self.label = label
    }

    public var body: some View {
        let side = textScale.size(size)
        let weight = theme.iconWeight + (bold ? 0.75 : 0)
        Group {
            if let image = IconImages.image(icon, set: theme.iconSet, weight: weight) {
                Image(platform: image).renderingMode(.template).resizable().scaledToFit()
            } else if case .symbol(let name) = iconAsset(icon, in: .sfSymbols) {
                // a symbol of the font's size draws a little bigger than the SVGs' box does
                Image(systemName: name).scaledFont(size * 0.9, weight: Font.Weight(strokeWeight: weight))
            }
        }
        .frame(width: side, height: side)
        .accessibilityHidden(label == nil)
        .accessibilityLabel(label ?? "")
    }
}

extension Label where Title == Text, Icon == Glyph {
    /// A title and an icon of the interface, the way `Label(_:systemImage:)` has them.
    @MainActor public init<S: StringProtocol>(_ title: S, icon: AppIcon, size: CGFloat = 14) {
        self.init { Text(title) } icon: { Glyph(icon, size: size) }
    }
}

extension View {
    /// An icon that turns while `on`, as the SF Symbols' rotate effect did: an SVG has no symbol effects of its own. None of the four moves with Reduce Motion on.
    public func glyphSpinning(_ on: Bool) -> some View { modifier(GlyphLoop(on: on, loop: GlyphSpin())) }
    /// An icon that bounces down while `on`.
    public func glyphBouncing(_ on: Bool) -> some View { modifier(GlyphLoop(on: on, loop: GlyphBounce())) }
    /// An icon that gives a little kick each time `trigger` changes, as the SF Symbols' bounce did.
    public func glyphKick(_ trigger: some Equatable) -> some View { modifier(GlyphKick(trigger: trigger)) }
    /// An icon that fades in and out while `on`. Only for something that lasts a moment: SwiftUI draws it, and one that lasts is a `LoopHostView`.
    public func glyphPulsing(_ on: Bool) -> some View { modifier(GlyphLoop(on: on, loop: GlyphPulse())) }
}

/// Puts `loop` on an icon only while `on`, someone can see the window and Reduce Motion is off. It is taken off the view and not told to rest: a `repeatForever`
/// that nobody can see, and at times one that was switched off, goes on drawing the whole window every frame.
private struct GlyphLoop<Loop: ViewModifier>: ViewModifier {
    let on: Bool
    let loop: Loop
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(Viewing.self) private var viewing: Viewing?

    @ViewBuilder func body(content: Content) -> some View {
        if on, reduceMotion == false, viewing?.animates ?? true { content.modifier(loop) } else { content }
    }
}

private struct GlyphSpin: ViewModifier {
    @State private var turned = false

    func body(content: Content) -> some View {
        content.rotationEffect(.degrees(turned ? 360 : 0))
            .animation(.linear(duration: 1).repeatForever(autoreverses: false), value: turned)
            .onAppear { turned = true }
    }
}

private struct GlyphBounce: ViewModifier {
    @State private var down = false

    func body(content: Content) -> some View {
        content.offset(y: down ? 2 : 0)
            .animation(.easeInOut(duration: 0.5).repeatForever(autoreverses: true), value: down)
            .onAppear { down = true }
    }
}

private struct GlyphPulse: ViewModifier {
    @State private var dim = false

    func body(content: Content) -> some View {
        content.opacity(dim ? 0.35 : 1)
            .animation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true), value: dim)
            .onAppear { dim = true }
    }
}

private struct GlyphKick<Trigger: Equatable>: ViewModifier {
    let trigger: Trigger
    @State private var up = false
    @State private var kicks = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.scaleEffect(up ? 1.3 : 1)
            .onChange(of: trigger) { kicks += 1 }
            // one task per kick, which a quicker one replaces, so two never fight over the scale
            .task(id: kicks) {
                guard kicks > 0, reduceMotion == false else { return }
                withAnimation(.spring(duration: 0.15)) { up = true }
                try? await Task.sleep(for: .milliseconds(150))
                guard Task.isCancelled == false else { return }
                withAnimation(.spring(duration: 0.3, bounce: 0.5)) { up = false }
            }
    }
}
