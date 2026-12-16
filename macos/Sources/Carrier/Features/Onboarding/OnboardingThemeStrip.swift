import CarrierCore
import CarrierUI
import SwiftUI

/// The themes in one row that scrolls sideways, for the first-run flow, where the three rows of Settings' `ThemeGallery` would not leave room for the rest of the step. A cell is the theme's
/// tile (`ThemeTile`, in the version the window shows) with its name under it, the chosen one with the accent's edge and a tick; the arrows at the sides scroll by three cells, left and right
/// choose the neighbor (`themeGalleryMove` with one row), and the strip scrolls until the chosen cell is whole. In a card it takes `settingsFlushSides()`.
struct OnboardingThemeStrip: View {
    let cells: [ThemeCell]
    let chosen: ThemeCell.ID
    let action: (ThemeCell.ID) -> Void

    @State private var position = ScrollPosition()
    @State private var scroll = Scroll(offset: 0, content: 0, width: 0)
    @FocusState private var focused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.pieceTheme) private var pieceTheme
    /// The room kept before the first cell and after the last where the strip reaches its card's edges (`settingsFlushSides`).
    @Environment(\.settingsFlushInset) private var inset

    private static let cellWidth: CGFloat = 140
    private static let gap = Tokens.Space.s10
    private static let cellsPerPage: CGFloat = 3

    private struct Scroll: Equatable {
        var offset: CGFloat, content: CGFloat, width: CGFloat
        var farthest: CGFloat { max(0, content - width) }
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: Self.gap) {
                ForEach(cells) { cell in
                    cellButton(cell).frame(width: Self.cellWidth).id(cell.id)
                }
            }
            .padding(.horizontal, inset)
        }
        // the height is the cells' own, whatever height is offered
        .fixedSize(horizontal: false, vertical: true)
        .scrollPosition($position)
        .onScrollGeometryChange(for: Scroll.self) { geometry in
            Scroll(offset: geometry.contentOffset.x, content: geometry.contentSize.width, width: geometry.containerSize.width)
        } action: { _, new in scroll = new }
        .overlay(alignment: .leading) { arrow(.chevronLeft, name: Copy.pieceThemesEarlier(), visible: scroll.offset > inset + 1, by: -1) }
        .overlay(alignment: .trailing) { arrow(.chevronRight, name: Copy.pieceThemesMore(), visible: scroll.offset < scroll.farthest - inset - 1, by: 1) }
        .focusable().focusEffectDisabled().focused($focused)
        .onKeyPress(keys: [.leftArrow, .rightArrow]) { press in
            guard let index = cells.firstIndex(where: { $0.id == chosen }) else { return .ignored }
            let next = themeGalleryMove(from: index, key: press.key == .leftArrow ? .left : .right, count: cells.count, rows: 1)
            if next != index { action(cells[next].id) }
            return .handled
        }
        .onChange(of: chosen) { scrollToChosen(animated: true) }
        // the first layout gives the strip its width after the first scroll, so scroll again once it has one
        .onChange(of: scroll.width) { old, _ in if old == 0 { scrollToChosen(animated: false) } }
        .onAppear { scrollToChosen(animated: false) }
        .accessibilityElement(children: .contain).accessibilityLabel(Copy.pieceThemes())
    }

    private func cellButton(_ cell: ThemeCell) -> some View {
        let isChosen = cell.id == chosen
        return Button {
            focused = true
            action(cell.id)
        } label: {
            VStack(spacing: Tokens.Space.s6) {
                ThemeTile(theme: cell.theme, scheme: colorScheme == .dark ? .dark : .light)
                    .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.card).strokeBorder(isChosen ? pieceTheme.accent : Color.clear, lineWidth: 2))
                // a tick before the name says which is chosen where the accent's edge is too faint to tell (a light Ayu, Rosé Pine or Everforest)
                HStack(spacing: Tokens.Space.s4) {
                    if isChosen { Glyph(.check, size: 11, bold: true) }
                    Text(cell.title).scaledFont(12).lineLimit(1)
                }
            }
            .padding(Tokens.Space.s4).frame(maxWidth: .infinity)
            .contentShape(RoundedRectangle(cornerRadius: Tokens.Radius.card))
        }
        .buttonStyle(StripCellStyle())
        .tooltip(cell.title)
        .accessibilityLabel(cell.title).accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    @ViewBuilder private func arrow(_ icon: AppIcon, name: String, visible: Bool, by direction: CGFloat) -> some View {
        if visible {
            IconButton(icon: icon, name: name, size: .large) {
                focused = true
                if reduceMotion { page(direction) } else { withAnimation(.smooth(duration: 0.3)) { page(direction) } }
            }
            // a 36 pt glass circle, as the gallery's
            .padding(Tokens.Space.s3).glassSurface(.regular.interactive(), in: Circle())
            .padding(.horizontal, Tokens.Space.s8).transition(reduceMotion ? .identity : .opacity)
        }
    }

    private func page(_ direction: CGFloat) {
        let by = direction * Self.cellsPerPage * (Self.cellWidth + Self.gap)
        position.scrollTo(x: min(max(0, scroll.offset + by), scroll.farthest))
    }

    private func scrollToChosen(animated: Bool) {
        if animated && !reduceMotion { withAnimation(.smooth(duration: 0.25)) { position.scrollTo(id: chosen) } } else { position.scrollTo(id: chosen) }
    }
}

/// A faint fill under the cell on hover and a stronger one while pressed, in 0.12 s, as the other pieces answer the pointer.
private struct StripCellStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration) }

    private struct Face: View {
        let configuration: ButtonStyleConfiguration
        @State private var hovered = false

        var body: some View {
            let fill = configuration.isPressed ? 0.2 : hovered ? 0.1 : 0
            configuration.label
                .background(RoundedRectangle(cornerRadius: Tokens.Radius.card).fill(Color.primary.opacity(fill)))
                .onPointerOver { hovered = $0 }
                .animation(.easeOut(duration: 0.12), value: fill)
        }
    }
}
