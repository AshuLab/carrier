import CarrierCore
import SwiftUI

/// Many colours as one control: swatches in a grid of fixed `columns`, in the order given, each a button that opens its own popover (`popover`, given the swatch's index) with the way to
/// change that colour. A swatch that differs from what it follows (`changed`) has a small marker at its corner, which is a shape and not a colour change of the swatch. The page puts the
/// grid in a row of its own and gives that row the one ↺ for all of them; the popover is the caller's, so its content and its own ↺ are too.
public struct SwatchGrid<Popover: View>: View {
    public struct Swatch {
        /// What the search finds the swatch by, and its anchor.
        let id: String
        /// What VoiceOver says: the colour's name.
        let name: String
        let color: Color
        let changed: Bool

        public init(id: String, name: String, color: Color, changed: Bool) { (self.id, self.name, self.color, self.changed) = (id, name, color, changed) }
    }

    let swatches: [Swatch]
    let columns: Int
    @ViewBuilder var popover: (Int) -> Popover
    @State private var open: Int?
    @Environment(\.colorScheme) private var scheme
    @Environment(\.pieceTheme) private var theme

    public init(swatches: [Swatch], columns: Int, @ViewBuilder popover: @escaping (Int) -> Popover) {
        (self.swatches, self.columns, self.popover) = (swatches, columns, popover)
    }

    public var body: some View {
        Grid(horizontalSpacing: Tokens.Space.s6, verticalSpacing: Tokens.Space.s6) {
            ForEach(0..<(swatches.count + columns - 1) / columns, id: \.self) { line in
                GridRow {
                    ForEach(line * columns..<min((line + 1) * columns, swatches.count), id: \.self) { swatch($0) }
                }
            }
        }
    }

    private func swatch(_ index: Int) -> some View {
        let item = swatches[index]
        return Button { open = index } label: {
            RoundedRectangle(cornerRadius: Tokens.Radius.control).fill(item.color)
                .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.control).strokeBorder(Color.primary.opacity(0.2), lineWidth: 0.5))
                .overlay(alignment: .topTrailing) {
                    if item.changed {
                        Circle().fill(theme.accentInk(scheme)).frame(width: 6, height: 6)
                            .overlay(Circle().strokeBorder(Color.white, lineWidth: 1.5)).padding(Tokens.Space.s3)
                    }
                }
                .frame(maxWidth: .infinity).frame(height: 34).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.name)
        .settingsAnchored(item.id)
        .popover(isPresented: Binding(get: { open == index }, set: { if $0 == false && open == index { open = nil } }), arrowEdge: .bottom) { popover(index) }
    }
}
