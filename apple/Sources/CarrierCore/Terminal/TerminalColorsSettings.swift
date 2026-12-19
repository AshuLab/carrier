import Foundation

/// The colours of the terminal's theme that the person has picked (Settings › Terminal › Colors), as the preferences keep them.
/// A colour that is `nil` follows the theme and reaches the terminal as the theme's own; one that is set replaces that colour of the theme in use and no other.
/// The theme in use is the app's, or the one chosen for the terminal, so changing the theme keeps what was picked.
public struct TerminalColorsSettings: Equatable, Codable, Sendable {
    public static let paletteSize = 16

    public var foreground: RGBA?
    public var background: RGBA?
    public var cursor: RGBA?
    public var cursorText: RGBA?
    public var bold: RGBA?
    public var selection: RGBA?
    /// The text inside a selection; `nil` leaves each character its own colour.
    public var selectionText: RGBA?
    public var searchMatch: RGBA?
    public var searchCurrent: RGBA?
    /// The ANSI colours, black to bright white: always sixteen entries, each `nil` while it follows the theme.
    public var palette: [RGBA?]

    public init(
        foreground: RGBA? = nil, background: RGBA? = nil, cursor: RGBA? = nil, cursorText: RGBA? = nil, bold: RGBA? = nil,
        selection: RGBA? = nil, selectionText: RGBA? = nil, searchMatch: RGBA? = nil, searchCurrent: RGBA? = nil, palette: [RGBA?] = []
    ) {
        self.foreground = foreground
        self.background = background
        self.cursor = cursor
        self.cursorText = cursorText
        self.bold = bold
        self.selection = selection
        self.selectionText = selectionText
        self.searchMatch = searchMatch
        self.searchCurrent = searchCurrent
        self.palette = (0..<Self.paletteSize).map { palette.indices.contains($0) ? palette[$0] : nil }
    }
}

/// A row of the Colors screen: what the page draws, the search finds and the preference keeps, so the three cannot disagree.
/// `title` and `detail` are keys of the copy, read through `Copy.word`; `subsection` is the group it is drawn in.
public struct TerminalColorRow {
    public let subsection: TerminalSubsection
    public let id: String
    public let title: String
    public let detail: String
    public let key: OptionalPreferenceKey<String>

    init(_ subsection: TerminalSubsection, _ id: String, _ title: String, _ detail: String, _ key: OptionalPreferenceKey<String>) {
        self.subsection = subsection
        self.id = id
        self.title = title
        self.detail = detail
        self.key = key
    }
}

extension TerminalColorsSettings {
    /// The nine colours that are not the palette's, in a fixed order (`TerminalColorsMappingTests` reads it by index); each subsection draws its own, in this order.
    public static let rows: [TerminalColorRow] = [
        TerminalColorRow(.textAndBackground, "foreground-color", "terminalSettingsColorsForeground", "terminalSettingsColorsForegroundDetail", Preference.terminalColorsForeground),
        TerminalColorRow(.textAndBackground, "background-color", "terminalSettingsColorsBackground", "terminalSettingsColorsBackgroundDetail", Preference.terminalColorsBackground),
        TerminalColorRow(.cursorColors, "cursor-color", "terminalSettingsColorsCursor", "terminalSettingsColorsCursorDetail", Preference.terminalColorsCursor),
        TerminalColorRow(.cursorColors, "cursor-text-color", "terminalSettingsColorsCursorText", "terminalSettingsColorsCursorTextDetail", Preference.terminalColorsCursorText),
        TerminalColorRow(.textAndBackground, "bold-text-color", "terminalSettingsColorsBold", "terminalSettingsColorsBoldDetail", Preference.terminalColorsBold),
        TerminalColorRow(.selection, "selection-color", "terminalSettingsColorsSelection", "terminalSettingsColorsSelectionDetail", Preference.terminalColorsSelection),
        TerminalColorRow(.selection, "selection-text-color", "terminalSettingsColorsSelectionText", "terminalSettingsColorsSelectionTextDetail", Preference.terminalColorsSelectionText),
        TerminalColorRow(.search, "search-match-color", "terminalSettingsColorsSearchMatch", "terminalSettingsColorsSearchMatchDetail", Preference.terminalColorsSearchMatch),
        TerminalColorRow(.search, "current-search-match-color", "terminalSettingsColorsSearchCurrent", "terminalSettingsColorsSearchCurrentDetail", Preference.terminalColorsSearchCurrent),
    ]

    /// The sixteen ANSI colours, black to bright white: the swatches of the grid, each found by its name.
    public static let paletteRows: [TerminalColorRow] = [
        Preference.terminalColorsPalette0, Preference.terminalColorsPalette1, Preference.terminalColorsPalette2, Preference.terminalColorsPalette3,
        Preference.terminalColorsPalette4, Preference.terminalColorsPalette5, Preference.terminalColorsPalette6, Preference.terminalColorsPalette7,
        Preference.terminalColorsPalette8, Preference.terminalColorsPalette9, Preference.terminalColorsPalette10, Preference.terminalColorsPalette11,
        Preference.terminalColorsPalette12, Preference.terminalColorsPalette13, Preference.terminalColorsPalette14, Preference.terminalColorsPalette15,
    ].enumerated().map { index, key in
        TerminalColorRow(.ansiColors, "ansi-color-\(index)", "terminalSettingsColorsAnsi\(index)", "terminalSettingsColorsAnsiDetail", key)
    }
}
