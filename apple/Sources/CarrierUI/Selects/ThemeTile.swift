import CarrierCore
import SwiftUI

/// A theme as a small card, in one version of it: the window's colour with "Aa" (its "a" selected as the terminal selects), a prompt on the sidebar's colour
/// with the terminal's block cursor, the accent as a hexagon and, under them, the terminal's sixteen colours as a honeycomb of two rows (the eight normal ones
/// and the eight bright ones). It draws every colour a theme gives the app and the terminal and takes its width from the room it is given, so it is the
/// theme's picture wherever one is shown: the gallery of themes, and any place that names a theme.
public struct ThemeTile: View {
    let colors: ThemeTileColors

    public init(colors: ThemeTileColors) { self.colors = colors }

    public init(theme: Theme, scheme: ThemeScheme) { self.init(colors: themeTileColors(theme, scheme: scheme)) }

    /// Width over height of the honeycomb: the hexagons and the gaps between them are shares of the width, so the card is the same drawing at any width.
    private static let honeycombAspect: CGFloat = 4.5
    /// How round the corners of a hexagon are, as a share of its width: enough to soften the points and still read as a hexagon.
    static let rounding: CGFloat = 0.22

    public var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s8) {
            HStack(spacing: Tokens.Space.s8) {
                sample
                prompt
                Spacer(minLength: Tokens.Space.none)
                RoundedHexagon(rounding: Self.rounding).fill(Color(colors.accent)).frame(width: 25, height: 29)
            }
            Honeycomb(palette: colors.palette).aspectRatio(Self.honeycombAspect, contentMode: .fit)
        }
        .padding(.horizontal, Tokens.Space.s10).padding(.vertical, Tokens.Space.s10)
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.card).fill(Color(colors.window)))
        .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.card).strokeBorder(Color.secondary.opacity(0.3), lineWidth: 1))
        .accessibilityHidden(true)
    }

    /// "Aa" with the second letter selected.
    private var sample: some View {
        let words = Copy.pieceThemeSample()
        return HStack(spacing: Tokens.Space.none) {
            Text(String(words.prefix(1))).foregroundStyle(Color(colors.ink))
            Text(String(words.dropFirst()))
                .foregroundStyle(Color(colors.selectionInk))
                .padding(.horizontal, Tokens.Space.s2)
                .background(RoundedRectangle(cornerRadius: Tokens.Radius.tiny).fill(Color(colors.selection)))
        }
        .scaledFont(18, weight: .semibold)
    }

    /// The prompt on the sidebar's colour, with the cursor in the accent.
    private var prompt: some View {
        HStack(spacing: Tokens.Space.s3) {
            Text(verbatim: "~/").scaledFont(12, weight: .bold, design: .monospaced).foregroundStyle(Color(colors.sidebarInk))
            RoundedRectangle(cornerRadius: Tokens.Radius.hair).fill(Color(colors.accent)).frame(width: 6, height: 12)
        }
        .padding(.horizontal, Tokens.Space.s8).padding(.vertical, Tokens.Space.s5)
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.small).fill(Color(colors.sidebar)))
    }
}

/// Sixteen hexagons in two rows, the second pushed half a hexagon so that they fit as a honeycomb, with a gap that shows the card's colour between them.
private struct Honeycomb: View {
    let palette: [RGBA]

    var body: some View {
        Canvas { context, size in
            let gap = size.width * 0.0175
            let width = (size.width - 7.5 * gap) / 8.5
            let height = width * 1.1547
            let hexagon = RoundedHexagon(rounding: ThemeTile.rounding)
            for (index, color) in palette.enumerated() {
                let row = CGFloat(index / 8), column = CGFloat(index % 8)
                let origin = CGPoint(x: column * (width + gap) + row * (width + gap) / 2, y: row * (height * 0.75 + gap * 0.866))
                let path = hexagon.path(in: CGRect(origin: origin, size: CGSize(width: width, height: height)))
                context.fill(path, with: .color(Color(color)))
                // a hairline so that the black of a dark window and the white of a light one do not vanish into it
                context.stroke(path, with: .color(Color.secondary.opacity(0.45)), lineWidth: 0.5)
            }
        }
    }
}

/// A hexagon with its point up and its corners rounded by `rounding` times its width.
private struct RoundedHexagon: Shape {
    let rounding: CGFloat

    func path(in rect: CGRect) -> Path {
        let quarter = rect.height / 4
        let corners = [
            CGPoint(x: rect.midX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY + quarter), CGPoint(x: rect.maxX, y: rect.maxY - quarter),
            CGPoint(x: rect.midX, y: rect.maxY), CGPoint(x: rect.minX, y: rect.maxY - quarter), CGPoint(x: rect.minX, y: rect.minY + quarter),
        ]
        var path = Path()
        // start on the middle of the side that ends at the first corner, and round each corner in turn
        path.move(to: CGPoint(x: (corners[5].x + corners[0].x) / 2, y: (corners[5].y + corners[0].y) / 2))
        for index in corners.indices {
            path.addArc(tangent1End: corners[index], tangent2End: corners[(index + 1) % corners.count], radius: rect.width * rounding)
        }
        path.closeSubpath()
        return path
    }
}
