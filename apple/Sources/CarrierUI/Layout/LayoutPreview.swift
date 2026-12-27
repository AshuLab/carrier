import CarrierCore
import SwiftUI

/// A miniature of the app's window as the layout and the glass are set now, so that each part is told at a glance: the rounded window with its three traffic
/// lights, the sidebar (a few rows, one selected), the toolbar over the panel (a navigation pill, the title, two round buttons) and the panel with one
/// message and its message box.
/// The panel is a rounded card or rests flat on the window, whose own corner it then follows; the card has its edge or not and its radius is
/// `layout.radius` (the window's own corner), with the corner of the message inside kept concentric (`LayoutMetrics.innerRadius`). The window's and the card's corners, and the
/// gap between the card and the window, are drawn at the same scale, so the radius reads against the window's own corner. It takes the values and reads no
/// preference, so a page can show a choice before it is saved; the message box is glass or flat as `glass` says.
public struct LayoutPreview: View {
    let layout: LayoutMetrics
    let glass: Bool
    /// The color of a solid sidebar; nil while it is see-through.
    let sidebarColor: Color?

    public init(layout: LayoutMetrics, glass: Bool, sidebarColor: Color? = nil) {
        self.layout = layout
        self.glass = glass
        self.sidebarColor = sidebarColor
    }

    /// How much smaller than the real window the lengths that depend on the layout (the corners, the gap, the card's inset) are drawn.
    private static let scale = 0.6
    private static let size = CGSize(width: 360, height: 220)
    private static let sidebarShare = 0.24
    /// Three levels over the window's color: a fill (card, buttons, selected row), a line (text, edges) and the accent for the person's message.
    private static let fill = 0.08
    private static let line = 0.22
    private static let accent = 0.3

    /// The window's own corner, which is the card's: the card sits true against it.
    private var windowRadius: Double { scaled(layout.radius) }
    private var cardRadius: Double { windowRadius }
    /// The room around the card, none when the panel rests on the window.
    private var margin: Double { layout.cards ? scaled(layout.gap) : Tokens.Space.none }
    private var cardInset: Double { layout.cards ? Tokens.Space.s12 : Tokens.Space.s8 }
    private func scaled(_ points: Double) -> Double { points * Self.scale }

    public var body: some View {
        let window = RoundedRectangle(cornerRadius: windowRadius, style: .continuous)
        HStack(spacing: Tokens.Space.none) {
            sidebar
            detail
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .background(window.fill(Color.themeWindow))
        .clipShape(window)
        .overlay(window.strokeBorder(Color.primary.opacity(Self.line), lineWidth: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Copy.appearanceLayoutPreview())
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s8) {
            HStack(spacing: Tokens.Space.s6) {
                ForEach([Color.red, .yellow, .green], id: \.self) { Circle().fill($0).frame(width: Tokens.Space.s8, height: Tokens.Space.s8) }
            }
            .frame(height: Tokens.Space.s24)
            ForEach(0..<4, id: \.self) { row in
                Capsule().fill(Color.primary.opacity(Self.line)).frame(height: Tokens.Space.s6)
                    .padding(.trailing, row == 0 ? Tokens.Space.s20 : Tokens.Space.s10 * Double(row))
                    .padding(.horizontal, Tokens.Space.s8)
                    .padding(.vertical, Tokens.Space.s4)
                    .background { if row == 0 { RoundedRectangle(cornerRadius: Tokens.Radius.small).fill(Color.primary.opacity(Self.fill)) } }
            }
            Spacer(minLength: Tokens.Space.none)
        }
        .padding(.horizontal, Tokens.Space.s8)
        .padding(.leading, sidebarColor == nil ? Tokens.Space.none : margin)
        .padding(.top, Tokens.Space.s4)
        .frame(width: Self.size.width * Self.sidebarShare)
        .frame(maxHeight: .infinity)
        .background { if let sidebarColor { sidebarSurface(sidebarColor) } }
    }

    /// A solid sidebar: a card like the panel's with cards, else a column with a line at its right.
    @ViewBuilder private func sidebarSurface(_ color: Color) -> some View {
        if layout.cards {
            let card = RoundedRectangle(cornerRadius: cardRadius, style: .continuous)
            card.fill(color)
                .overlay { if layout.bordered { card.strokeBorder(Color.primary.opacity(Self.line), lineWidth: 1) } }
                .padding([.leading, .top, .bottom], margin)
        } else {
            color.overlay(alignment: .trailing) { Color.primary.opacity(Self.fill).frame(width: 1) }
        }
    }

    /// The toolbar runs over the top of the panel, as the window's does, and the panel's content starts under it.
    private var detail: some View {
        ZStack(alignment: .top) {
            panel
            toolbar
        }
        .padding([.leading, .trailing, .bottom], margin)
        .padding(.top, margin)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var toolbar: some View {
        HStack(spacing: Tokens.Space.s8) {
            Capsule().fill(Color.primary.opacity(Self.fill)).frame(width: Tokens.Space.s34, height: Tokens.Space.s14)
            Capsule().fill(Color.primary.opacity(Self.line)).frame(width: Tokens.Space.s54, height: Tokens.Space.s5)
            Spacer(minLength: Tokens.Space.none)
            Circle().fill(Color.primary.opacity(Self.fill)).frame(width: Tokens.Space.s14, height: Tokens.Space.s14)
            Circle().fill(Color.primary.opacity(Self.fill)).frame(width: Tokens.Space.s14, height: Tokens.Space.s14)
        }
        .padding(.horizontal, cardInset)
        .frame(height: Tokens.Space.s24)
    }

    private var panel: some View {
        let card = RoundedRectangle(cornerRadius: cardRadius, style: .continuous)
        return VStack(alignment: .leading, spacing: Tokens.Space.s8) {
            message
            ForEach([Tokens.Space.s54, Tokens.Space.s90], id: \.self) { spare in
                // the room left of each line is fixed, not a share of a container: `containerRelativeFrame` measures the window, not this drawing
                Capsule().fill(Color.primary.opacity(Self.line)).frame(height: Tokens.Space.s5).padding(.trailing, spare)
            }
            Spacer(minLength: Tokens.Space.none)
            messageBox
        }
        .padding(.horizontal, cardInset)
        .padding(.bottom, cardInset)
        .padding(.top, Tokens.Space.s24 + Tokens.Space.s6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { if layout.cards { card.fill(Color.primary.opacity(Self.fill)) } }
        .overlay { if layout.bordered { card.strokeBorder(Color.primary.opacity(Self.line), lineWidth: 1) } }
    }

    /// The person's message, a bubble whose corners are concentric with the card's.
    private var message: some View {
        RoundedRectangle(cornerRadius: min(scaled(layout.innerRadius(inset: Tokens.Space.s4)), Tokens.Space.s10), style: .continuous)
            .fill(.tint.opacity(Self.accent))
            .frame(width: Self.size.width * 0.32, height: Tokens.Space.s20)
            .frame(maxWidth: .infinity, alignment: .trailing)
    }

    @ViewBuilder private var messageBox: some View {
        let box = Capsule()
        ZStack(alignment: .trailing) {
            if glass {
                box.fill(.clear).glassEffect(.regular, in: box)
            } else {
                box.fill(Color.primary.opacity(Self.fill)).overlay(box.strokeBorder(Color.primary.opacity(Self.line), lineWidth: 1))
            }
            Circle().fill(.tint).frame(width: Tokens.Space.s14, height: Tokens.Space.s14).padding(.trailing, Tokens.Space.s4)
        }
        .frame(height: Tokens.Space.s24)
    }
}
