import CarrierCore
import CarrierUI
import SwiftUI

/// A column of ticks at the left edge of the conversation, one per turn, to move around a long one: the turns on screen are in the theme's colour,
/// the column rests as thin marks and opens up when the pointer is over it, the ticks near the pointer growing like the Dock's icons; a tick under the pointer says what the turn was in a card beside the column, and a click scrolls there. More turns than fit scroll
/// inside the column, which fades out at both ends so it never grows, and keeps the first turn on screen in the middle.
struct ConversationTimeline: View {
    @Environment(\.pieceTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let markers: [TurnMarker]
    /// The turns on screen.
    let current: Set<String>
    let select: (String) -> Void
    @State private var hovered: String?
    /// Whether the pointer is over the column: it rests as thin marks and opens up under the pointer.
    @State private var expanded = false

    private let pitch: CGFloat = 11
    /// The room between the edge and the ticks, and the column's width with it: the longest tick (26) and that room. The card keeps the same 8 pt from the column.
    private let inset = Tokens.Space.s12
    private var columnWidth: CGFloat { inset + 26 }
    private let height: CGFloat = 240

    var body: some View {
        let shown = markers.first { $0.id == hovered }
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: Tokens.Space.none) {
                    ForEach(Array(markers.enumerated()), id: \.element.id) { index, marker in
                        tick(marker, index: index).id(marker.id)
                    }
                }
                .padding(.vertical, Tokens.Space.s22)
            }
            .scrollClipDisabled(false)
            .frame(width: columnWidth, height: min(height, CGFloat(markers.count) * pitch + 44))
            // the ends fade out, so a long conversation does not make the column taller
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.16), .init(color: .black, location: 0.84), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
            .onChange(of: current, initial: true) { _, turns in
                guard let id = markers.first(where: { turns.contains($0.id) })?.id else { return }
                withAnimation(reduceMotion ? nil : .smooth(duration: 0.25)) { proxy.scrollTo(id, anchor: .center) }
            }
        }
        .onHover { inside in withAnimation(.easeOut(duration: 0.15)) { expanded = inside } }
        .overlay(alignment: .leading) {
            card(shown).offset(x: columnWidth + Tokens.Space.s8).allowsHitTesting(false)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Copy.chatTimelineLabel())
    }

    /// The width of a tick: like the Dock, the one under the pointer is the longest and its neighbours follow a bell curve around it.
    private func width(at index: Int) -> CGFloat {
        guard expanded else { return 7 }
        guard let under = markers.firstIndex(where: { $0.id == hovered }) else { return 14 }
        let distance = Double(index - under)
        return 14 + 12 * exp(-distance * distance / 6)
    }

    private func tick(_ marker: TurnMarker, index: Int) -> some View {
        let active = current.contains(marker.id)
        let over = marker.id == hovered
        return Button { select(marker.id) } label: {
            Capsule()
                .fill(active ? theme.accent : Color.primary.opacity(over ? 0.7 : 0.28))
                .frame(width: width(at: index), height: 2.5)
                .frame(width: 34, height: pitch, alignment: .leading)
                .padding(.leading, inset)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { inside in withAnimation(.spring(duration: 0.22, bounce: 0.2)) { hovered = inside ? marker.id : (hovered == marker.id ? nil : hovered) } }
        .accessibilityLabel(marker.title)
    }

    /// What the turn was: the person's message over the start of the answer. Always laid out, so it fades in and out.
    private func card(_ marker: TurnMarker?) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s8) {
            Text(marker?.title ?? "").scaledFont(13.5, weight: .semibold).lineLimit(2).lineSpacing(2)
            if marker?.preview.isEmpty == false {
                // the start of the answer is a step quieter than the title, not so quiet that the glass behind it wins
                Text(marker?.preview ?? "").scaledFont(12.5).foregroundStyle(Color.primary.opacity(0.72)).lineLimit(4).lineSpacing(3)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: 320, alignment: .leading)
        .padding(.horizontal, Tokens.Space.s16).padding(.vertical, Tokens.Space.s14)
        .glassSurface(in: RoundedRectangle(cornerRadius: Tokens.Radius.roomy))
        .opacity(marker == nil ? 0 : 1)
        .animation(.easeOut(duration: 0.15), value: marker?.id)
    }
}
