import CarrierCore
import SwiftUI

extension HostColor {
    /// The three steps of the hue in `design/tokens.json`: the muted tint of a header or a box, the bright swatch of a picker and the text step of a glyph over the tint.
    private var steps: (tint: SchemePair<UInt32>, swatch: SchemePair<UInt32>, text: SchemePair<UInt32>) {
        switch self {
        case .red: (Tokens.ProjectColor.red, Tokens.ProjectColorSwatch.red, Tokens.ProjectColorText.red)
        case .orange: (Tokens.ProjectColor.orange, Tokens.ProjectColorSwatch.orange, Tokens.ProjectColorText.orange)
        case .yellow: (Tokens.ProjectColor.yellow, Tokens.ProjectColorSwatch.yellow, Tokens.ProjectColorText.yellow)
        case .lime: (Tokens.ProjectColor.lime, Tokens.ProjectColorSwatch.lime, Tokens.ProjectColorText.lime)
        case .green: (Tokens.ProjectColor.green, Tokens.ProjectColorSwatch.green, Tokens.ProjectColorText.green)
        case .teal: (Tokens.ProjectColor.teal, Tokens.ProjectColorSwatch.teal, Tokens.ProjectColorText.teal)
        case .blue: (Tokens.ProjectColor.blue, Tokens.ProjectColorSwatch.blue, Tokens.ProjectColorText.blue)
        case .purple: (Tokens.ProjectColor.purple, Tokens.ProjectColorSwatch.purple, Tokens.ProjectColorText.purple)
        case .fuchsia: (Tokens.ProjectColor.fuchsia, Tokens.ProjectColorSwatch.fuchsia, Tokens.ProjectColorText.fuchsia)
        case .pink: (Tokens.ProjectColor.pink, Tokens.ProjectColorSwatch.pink, Tokens.ProjectColorText.pink)
        case .mint: (Tokens.ProjectColor.mint, Tokens.ProjectColorSwatch.mint, Tokens.ProjectColorText.mint)
        case .cyan: (Tokens.ProjectColor.cyan, Tokens.ProjectColorSwatch.cyan, Tokens.ProjectColorText.cyan)
        case .indigo: (Tokens.ProjectColor.indigo, Tokens.ProjectColorSwatch.indigo, Tokens.ProjectColorText.indigo)
        case .brown: (Tokens.ProjectColor.brown, Tokens.ProjectColorSwatch.brown, Tokens.ProjectColorText.brown)
        case .gray: (Tokens.ProjectColor.gray, Tokens.ProjectColorSwatch.gray, Tokens.ProjectColorText.gray)
        }
    }

    /// What a host's header and box are tinted with: the muted hue a project's tile has. Not `color`, which is the system's own and is what an account's mark uses.
    public var tint: Color { Color(steps.tint) }
    /// The bright step for the picker's swatches and mark cells.
    public var swatch: Color { Color(steps.swatch) }
    /// The step a host's glyph is drawn in over its tint.
    public var textColor: Color { Color(steps.text) }
}
