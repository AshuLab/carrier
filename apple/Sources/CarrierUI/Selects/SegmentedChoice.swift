#if os(macOS)
import CarrierCore
import SwiftUI

/// A few choices that exclude each other, in one quiet capsule: the chosen one is a single piece of the system's glass (`glassSurface`, interactive; a flat fill with Glass off) that
/// swells under the pointer, follows it while it is pressed and settles on the nearest choice with a spring, as a segmented control of the Mac's toolbars does.
/// The choices are as wide as the widest one, so the piece does not change size as it moves, and every one has the same type and padding whether chosen or not.
/// With `fills` they share the width they are given; with a `tint` the piece is a soft fill of that colour with an edge of it, and the chosen word is the colour
/// lifted or deepened until it reads (`SoftPill`: 4.5:1 over the fill for any colour the person chose, which a fixed white did not for a light one).
public struct SegmentedChoice<Value: Hashable>: View {
    let options: [(value: Value, title: String, icon: AppIcon?)]
    @Binding var selection: Value

    private let tint: RGBA?
    private let fills: Bool

    public init(options: [(value: Value, title: String, icon: AppIcon?)], selection: Binding<Value>, tint: RGBA? = nil, fills: Bool = false) {
        self.options = options
        self._selection = selection
        self.tint = tint
        self.fills = fills
    }

    @State private var rowSize = CGSize.zero
    /// Where the left edge of the piece is while the pointer holds it; nil when it rests on a choice.
    @State private var held: CGFloat?
    @Environment(\.isEnabled) private var enabled
    @Environment(\.colorScheme) private var scheme

    /// The colours of a tinted piece in the scheme in force.
    private var soft: SoftPill? { tint.map { SoftPill(tint: $0, scheme: scheme == .dark ? .dark : .light) } }

    private var index: Int { options.firstIndex { $0.value == selection } ?? 0 }
    private var slot: CGFloat { options.isEmpty ? 0 : rowSize.width / CGFloat(options.count) }
    private var thumbX: CGFloat { held ?? CGFloat(index) * slot }

    public var body: some View {
        let soft = soft
        return EqualWidthRow(fills: fills) {
            ForEach(Array(options.enumerated()), id: \.offset) { position, option in
                label(option, position: position, soft: soft)
            }
        }
        .background(alignment: .leading) { thumb }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { rowSize = $0 }
        .contentShape(Capsule())
        .gesture(press)
        .padding(Tokens.Space.s2)
        .background(Capsule().fill(Color.primary.opacity(0.06)))
        .opacity(enabled ? 1 : 0.5)
        .allowsHitTesting(enabled)
        .accessibilityElement(children: .contain)
    }

    /// The piece of glass: as wide and as tall as one choice. While it is held it swells into a bubble of clear glass, 20% wider and 40% taller, through which
    /// the words are seen; it is drawn at that size and not stretched, so its ends stay round. It shrinks back onto the choice it settles on.
    private var thumb: some View {
        // a tinted piece stays its size: the bubble is clear glass, and the colour is what says the value
        let bubble = held != nil && tint == nil
        let width = bubble ? slot * 1.2 : slot
        return Group {
            if let soft {
                Capsule().fill(Color(soft.fill)).overlay(Capsule().strokeBorder(Color(soft.edge), lineWidth: 1))
            } else {
                Capsule().fill(.clear)
                    .glassSurface(bubble ? .clear.interactive() : .regular.interactive(), flat: Color.primary.opacity(bubble ? 0.14 : 0.1), in: .capsule)
            }
        }
            .frame(width: width, height: bubble ? rowSize.height * 1.4 : rowSize.height)
            .offset(x: thumbX - (width - slot) / 2)
            .animation(bubble ? .interactiveSpring() : .spring(duration: 0.45, bounce: 0.3), value: thumbX)
            .animation(.spring(duration: 0.3, bounce: 0.35), value: bubble)
            .allowsHitTesting(false)
    }

    private func label(_ option: (value: Value, title: String, icon: AppIcon?), position: Int, soft: SoftPill?) -> some View {
        let on = position == index
        return HStack(spacing: Tokens.Space.s5) {
            if let icon = option.icon { Glyph(icon, size: 11) }
            Text(option.title).scaledFont(fills ? 11.5 : 12, weight: .medium).lineLimit(1).minimumScaleFactor(fills ? 0.75 : 1)
        }
        .foregroundStyle(on ? (soft.map { Color($0.ink) } ?? Color.primary) : Color.secondary)
        .padding(.horizontal, fills ? Tokens.Space.s8 : Tokens.Space.s14).padding(.vertical, Tokens.Space.s4)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { selection = option.value }
    }

    /// A press anywhere on the row lifts the piece under the pointer; letting go chooses the nearest choice, which a click is as well.
    private var press: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { drag in held = min(max(drag.location.x - slot / 2, 0), max(rowSize.width - slot, 0)) }
            .onEnded { drag in
                if let chosen = position(at: drag.location.x) { selection = options[chosen].value }
                held = nil
            }
    }

    private func position(at x: CGFloat) -> Int? {
        guard slot > 0, options.isEmpty == false else { return nil }
        return min(max(Int(x / slot), 0), options.count - 1)
    }
}
#endif
