import CarrierCore
import SwiftUI

/// The themes as cells in three fixed rows that fill column by column and scroll sideways, so the page keeps its height however many themes there
/// are: a cell is the theme's tile (`ThemeTile`, in the version the window shows) with the name under it, the chosen one with the accent's edge. Half a column is cut at the
/// right edge while there are cells beyond it, an arrow at each side scrolls by a page of columns (hidden when it cannot scroll further), and with
/// the keyboard up and down move one cell inside a column and left and right one column, choosing as they go (`themeGalleryMove`); the gallery
/// scrolls until the chosen cell is whole. It takes the cells and the chosen one's id and says which was picked; the terminal's gallery gives it a
/// first cell of its own.
public struct ThemeGallery: View {
    let cells: [ThemeCell]
    let chosen: ThemeCell.ID
    let action: (ThemeCell.ID) -> Void

    public init(cells: [ThemeCell], chosen: ThemeCell.ID, action: @escaping (ThemeCell.ID) -> Void) {
        self.cells = cells
        self.chosen = chosen
        self.action = action
    }

    @State private var position = ScrollPosition()
    @State private var scroll = Scroll(offset: 0, content: 0, width: 0)
    @State private var viewport: CGFloat = 0
    // a click on a cell puts the keyboard in the gallery, so the arrows work right after picking one with the mouse
    @FocusState private var focused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The room kept before the first column and after the last where the gallery reaches its card's edges (`settingsFlushSides`).
    @Environment(\.settingsFlushInset) private var inset

    #if os(iOS)
    // two rows of wider cells: at three and a half columns a phone squeezes the tile until its sample is gone
    private static let rows = 2
    #else
    private static let rows = 3
    #endif
    private static let gap = Tokens.Space.s10
    private static let columnsPerPage: CGFloat = 3

    /// Where the gallery is scrolled to and how long it and its window are; what the arrows show and scroll by.
    private struct Scroll: Equatable {
        var offset: CGFloat, content: CGFloat, width: CGFloat
        var farthest: CGFloat { max(0, content - width) }
        /// Whether a cell is hidden that way: the room at the ends (`inset`) is nothing to scroll to.
        func canGoBack(past inset: CGFloat) -> Bool { offset > inset + 1 }
        func canGoForward(past inset: CGFloat) -> Bool { offset < farthest - inset - 1 }
    }

    #if os(iOS)
    private func column(in width: CGFloat) -> CGFloat { 160 }
    #else
    private func column(in width: CGFloat) -> CGFloat { max(0, (width - inset - Self.columnsPerPage * Self.gap) / 3.5) }
    #endif

    public var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHGrid(rows: Array(repeating: GridItem(.flexible(), spacing: Self.gap), count: Self.rows), spacing: Self.gap) {
                ForEach(cells) { cell in
                    ThemeCellButton(cell: cell, chosen: cell.id == chosen, focused: focused) {
                        focused = true
                        action(cell.id)
                    }
                        // three columns and half of the next one fill the width, so there is always something cut at the edge while there is more
                        .frame(width: column(in: viewport))
                        .id(cell.id)
                }
            }
            .padding(.horizontal, inset)
        }
        // the height is the three rows' own, whatever height is offered: flexible rows would otherwise shrink to their minimum in a view that offers little
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self, of: \.size.width) { viewport = $0 }
        .scrollPosition($position)
        .onScrollGeometryChange(for: Scroll.self) { geometry in
            Scroll(offset: geometry.contentOffset.x, content: geometry.contentSize.width, width: geometry.containerSize.width)
        } action: { _, new in scroll = new }
        #if os(macOS) // a finger swipes; the arrows are for the pointer
        .overlay(alignment: .leading) { arrow(.chevronLeft, name: Copy.pieceThemesEarlier(), visible: scroll.canGoBack(past: inset), by: -1) }
        .overlay(alignment: .trailing) { arrow(.chevronRight, name: Copy.pieceThemesMore(), visible: scroll.canGoForward(past: inset), by: 1) }
        #endif
        .focusable().focusEffectDisabled().focused($focused)
        .onKeyPress(keys: [.upArrow, .downArrow, .leftArrow, .rightArrow]) { press in
            guard let index = cells.firstIndex(where: { $0.id == chosen }) else { return .ignored }
            let key: ThemeGalleryKey = switch press.key {
            case .upArrow: .up
            case .downArrow: .down
            case .leftArrow: .left
            default: .right
            }
            let next = themeGalleryMove(from: index, key: key, count: cells.count, rows: Self.rows)
            if next != index { action(cells[next].id) }
            return .handled
        }
        .onChange(of: chosen) { scrollToChosen(animated: true) }
        // the first layout gives the viewport its width after the first scroll, so scroll again once it has one
        .onChange(of: viewport) { old, _ in if old == 0 { scrollToChosen(animated: false) } }
        .onAppear { scrollToChosen(animated: false) }
        .accessibilityElement(children: .contain).accessibilityLabel(Copy.pieceThemes())
    }

    /// The least the gallery moves for the chosen cell to be whole.
    private func scrollToChosen(animated: Bool) {
        if animated && !reduceMotion { withAnimation(.smooth(duration: 0.25)) { position.scrollTo(id: chosen) } } else { position.scrollTo(id: chosen) }
    }

    @ViewBuilder private func arrow(_ icon: AppIcon, name: String, visible: Bool, by direction: CGFloat) -> some View {
        if visible {
            IconButton(icon: icon, name: name, size: .large) {
                // the arrow can hide itself at the end of the scroll, so the keyboard goes back to the gallery rather than to nowhere
                focused = true
                if reduceMotion { page(direction) } else { withAnimation(.smooth(duration: 0.3)) { page(direction) } }
            }
            // a 36 pt glass circle, as tall as the capsule of ‹ ›
            .padding(Tokens.Space.s3).glassSurface(.regular.interactive(), in: Circle())
            .padding(.horizontal, Tokens.Space.s8).transition(reduceMotion ? .identity : .opacity)
        }
    }

    /// About a page of columns: three of them.
    private func page(_ direction: CGFloat) {
        let by = direction * Self.columnsPerPage * (column(in: scroll.width) + Self.gap)
        position.scrollTo(x: min(max(0, scroll.offset + by), scroll.farthest))
    }
}

/// One cell: the theme's tile in the version the window shows, its name under it, and the accent's edge on the tile when it is the chosen one.
private struct ThemeCellButton: View {
    let cell: ThemeCell
    let chosen: Bool
    /// The gallery has the keyboard: the chosen cell, the one the arrows move from, carries a ring inside its edge.
    let focused: Bool
    let action: () -> Void
    @Environment(\.pieceTheme) private var pieceTheme
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Button(action: action) {
            VStack(spacing: Tokens.Space.s6) {
                ThemeTile(theme: cell.theme, scheme: colorScheme == .dark ? .dark : .light)
                    .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.card).strokeBorder(chosen ? pieceTheme.accent : Color.clear, lineWidth: 2))
                    .overlay {
                        if chosen && focused {
                            RoundedRectangle(cornerRadius: Tokens.Radius.card).inset(by: Tokens.Space.s3).strokeBorder(Color.primary.opacity(0.6), lineWidth: 1)
                        }
                    }
                // a tick before the name says which is chosen where the accent's edge is too faint to tell (a light Ayu, Rosé Pine or Everforest)
                HStack(spacing: Tokens.Space.s4) {
                    if chosen { Glyph(.check, size: 11, bold: true) }
                    Text(cell.title).scaledFont(12).lineLimit(1)
                }
            }
            .padding(Tokens.Space.s4).frame(maxWidth: .infinity)
            .contentShape(RoundedRectangle(cornerRadius: Tokens.Radius.card))
        }
        .buttonStyle(ThemeCellButtonStyle())
        .tooltip(cell.title)
        .accessibilityLabel(cell.title).accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

/// A faint fill under the cell on hover and a stronger one while pressed, in 0.12 s, as the other pieces answer the pointer.
private struct ThemeCellButtonStyle: ButtonStyle {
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
