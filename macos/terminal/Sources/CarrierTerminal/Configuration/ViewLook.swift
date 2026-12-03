import CoreGraphics
import Foundation

// The look of the views the package ships (the context chips, the history and completions list, the find bar and the command line's height):
// the fields are in `TerminalConfiguration.Input` and `TerminalConfiguration.Find`; their ranges and the clamp are here.
// Each default is the literal the view had before it was a setting, so a pane looks the same until someone changes one.

/// The weight of a context chip's text.
public enum ChipWeight: String, CaseIterable, Codable, Sendable { case regular, medium, semibold, bold }

/// What the find bar is drawn on: one of the system's materials, from the most see-through to the most solid.
/// `bar` is the system's material for toolbars and bars.
public enum FindMaterial: String, CaseIterable, Codable, Sendable { case ultraThin, thin, regular, thick, ultraThick, bar }

extension TerminalConfiguration.Input {
    // Context chips
    public static let chipGapRange: ClosedRange<CGFloat> = 0...16
    public static let chipIconGapRange: ClosedRange<CGFloat> = 0...12
    public static let chipFontStepRange: ClosedRange<CGFloat> = 0...6
    public static let chipPaddingXRange: ClosedRange<CGFloat> = 0...16
    public static let chipPaddingYRange: ClosedRange<CGFloat> = 0...12
    public static let chipBackgroundOpacityRange: ClosedRange<Double> = 0...0.5
    public static let chipCornerRadiusRange: ClosedRange<CGFloat> = 0...16
    public static let chipBorderOpacityRange: ClosedRange<Double> = 0...1
    public static let chipDimmedOpacityRange: ClosedRange<Double> = 0.1...1
    // The list
    public static let menuRowExtraRange: ClosedRange<CGFloat> = 0...24
    public static let menuRowGapRange: ClosedRange<CGFloat> = 0...12
    public static let menuRowCornerRadiusRange: ClosedRange<CGFloat> = 0...16
    public static let menuPaddingXRange: ClosedRange<CGFloat> = 0...24
    public static let menuIconGapRange: ClosedRange<CGFloat> = 0...16
    public static let menuIconWidthRange: ClosedRange<CGFloat> = 8...32
    public static let menuIconFontStepRange: ClosedRange<CGFloat> = 0...6
    public static let menuFooterFontStepRange: ClosedRange<CGFloat> = 0...6
    /// For `menuIconOpacity`, `menuTextOpacity`, `menuEmptyOpacity` and `menuFooterOpacity`.
    public static let menuOpacityRange: ClosedRange<Double> = 0.1...1
    // The command line
    public static let editorMaxLinesRange: ClosedRange<Int> = 1...20

    /// The smallest a chip's text, a list's icon or its footer gets, however big the step: the least font size a pane can have.
    /// It keeps a big step on a small font readable; it only acts where the step would take the text under it.
    public static let leastTextSize = TerminalConfiguration.Appearance.fontSizeRange.lowerBound

    /// `fontSize` less `step`, never under `leastTextSize`.
    public static func smallerSize(_ fontSize: CGFloat, step: CGFloat) -> CGFloat { max(fontSize - step, leastTextSize) }
}

extension TerminalConfiguration.Find {
    public static let paddingRange: ClosedRange<CGFloat> = 0...16
    public static let cornerRadiusRange: ClosedRange<CGFloat> = 0...24
    public static let marginRange: ClosedRange<CGFloat> = 0...24
    public static let spacingRange: ClosedRange<CGFloat> = 0...16
    public static let fieldMinWidthRange: ClosedRange<CGFloat> = 60...240
    public static let fieldMaxWidthRange: ClosedRange<CGFloat> = 120...480
    public static let countMinWidthRange: ClosedRange<CGFloat> = 24...120

    /// The search field's widths as drawn: the largest is never under the least (each has its own range, which overlap).
    public var fieldWidths: (min: CGFloat, max: CGFloat) { (fieldMinWidth, max(fieldMaxWidth, fieldMinWidth)) }

    /// The search field's width and the whole bar's (margins excluded) in a pane `paneWidth` wide: the field takes the room the margins, the padding, the count,
    /// the system controls and the gaps leave, between its two widths.
    /// ponytail: the controls' width is a measured constant (`FixedStyle.findControlsWidth`), not read from the system; it moves with a control size change.
    public func barWidths(paneWidth: CGFloat) -> (field: CGFloat, bar: CGFloat) {
        let others = 2 * padding + countMinWidth + FixedStyle.findControlsWidth + 3 * spacing
        let field = min(max(paneWidth - 2 * margin - others, fieldWidths.min), fieldWidths.max)
        return (field, field + others)
    }
}

extension TerminalConfiguration {
    /// The clamp of everything above, called by `validated()`; a number that is not finite is the range's lower bound.
    func validateViewLook(_ value: inout TerminalConfiguration) {
        typealias I = Input
        value.input.chipGap = clamp(input.chipGap, I.chipGapRange)
        value.input.chipIconGap = clamp(input.chipIconGap, I.chipIconGapRange)
        value.input.chipFontStep = clamp(input.chipFontStep, I.chipFontStepRange)
        value.input.chipPaddingX = clamp(input.chipPaddingX, I.chipPaddingXRange)
        value.input.chipPaddingY = clamp(input.chipPaddingY, I.chipPaddingYRange)
        value.input.chipBackgroundOpacity = clamp(input.chipBackgroundOpacity, I.chipBackgroundOpacityRange)
        value.input.chipCornerRadius = clamp(input.chipCornerRadius, I.chipCornerRadiusRange)
        value.input.chipBorderOpacity = clamp(input.chipBorderOpacity, I.chipBorderOpacityRange)
        value.input.chipDimmedOpacity = clamp(input.chipDimmedOpacity, I.chipDimmedOpacityRange)
        value.input.menuRowExtra = clamp(input.menuRowExtra, I.menuRowExtraRange)
        value.input.menuRowGap = clamp(input.menuRowGap, I.menuRowGapRange)
        value.input.menuRowCornerRadius = clamp(input.menuRowCornerRadius, I.menuRowCornerRadiusRange)
        value.input.menuPaddingX = clamp(input.menuPaddingX, I.menuPaddingXRange)
        value.input.menuIconGap = clamp(input.menuIconGap, I.menuIconGapRange)
        value.input.menuIconWidth = clamp(input.menuIconWidth, I.menuIconWidthRange)
        value.input.menuIconOpacity = clamp(input.menuIconOpacity, I.menuOpacityRange)
        value.input.menuIconFontStep = clamp(input.menuIconFontStep, I.menuIconFontStepRange)
        value.input.menuTextOpacity = clamp(input.menuTextOpacity, I.menuOpacityRange)
        value.input.menuEmptyOpacity = clamp(input.menuEmptyOpacity, I.menuOpacityRange)
        value.input.menuFooterOpacity = clamp(input.menuFooterOpacity, I.menuOpacityRange)
        value.input.menuFooterFontStep = clamp(input.menuFooterFontStep, I.menuFooterFontStepRange)
        value.input.editorMaxLines = min(max(input.editorMaxLines, I.editorMaxLinesRange.lowerBound), I.editorMaxLinesRange.upperBound)
        typealias F = Find
        value.find.padding = clamp(find.padding, F.paddingRange)
        value.find.cornerRadius = clamp(find.cornerRadius, F.cornerRadiusRange)
        value.find.margin = clamp(find.margin, F.marginRange)
        value.find.spacing = clamp(find.spacing, F.spacingRange)
        value.find.fieldMinWidth = clamp(find.fieldMinWidth, F.fieldMinWidthRange)
        value.find.fieldMaxWidth = clamp(find.fieldMaxWidth, F.fieldMaxWidthRange)
        value.find.countMinWidth = clamp(find.countMinWidth, F.countMinWidthRange)
    }
}
