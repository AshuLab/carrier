import CarrierCore
import CarrierUI
import SwiftUI

/// Settings › Terminal › Colors › ANSI palette: the sixteen colours programs ask for by number, one row. A `SwatchGrid`, 8 by 2, black to bright white in two lines; one ↺ by the title
/// takes all sixteen back to the theme (`TerminalRestore.palette`); a swatch the person changed has a marker; pressing one opens a popover with the same two discs as any colour
/// and, only while that colour was picked, an icon-only ↺ that takes it alone back.
struct TerminalPaletteRow: View {
    /// What the theme gives for each of the sixteen.
    let theme: [RGBA]
    /// What is stored for each, read again whenever a preference changes.
    @State private var stored = Self.readStored()

    private static func readStored() -> [String?] {
        let preferences = AppPreferences()
        return TerminalColorsSettings.paletteRows.map { preferences.value($0.key) }
    }

    var body: some View {
        let rows = TerminalColorsSettings.paletteRows
        SettingsStackedRow(id: TerminalRestore.palette.id, title: Copy.terminalSettingsColorsPalette(), detail: Copy.terminalSettingsColorsPaletteDetail(), first: true) {
            SwatchGrid(
                swatches: rows.indices.map { index in
                    .init(
                        id: rows[index].id, name: Copy.word(rows[index].title) ?? rows[index].title,
                        color: Color(stored[index].flatMap(RGBA.init(hexString:)) ?? theme[index]), changed: TerminalRestore.isModified(stored: stored[index], default: nil))
                }, columns: 8
            ) { PaletteSwatchPopover(row: rows[$0], theme: theme[$0]) }
        }
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)) { _ in stored = Self.readStored() }
    }
}

/// The popover of one swatch: its name, the two discs, and the ↺ of that colour alone while it is picked.
private struct PaletteSwatchPopover: View {
    let row: TerminalColorRow
    let theme: RGBA
    @AppStorage private var stored: String?
    @Environment(\.colorScheme) private var scheme
    @Environment(\.pieceTheme) private var pieceTheme

    init(row: TerminalColorRow, theme: RGBA) {
        self.row = row
        self.theme = theme
        _stored = AppStorage(row.key)
    }

    var body: some View {
        let name = Copy.word(row.title) ?? row.title
        VStack(alignment: .leading, spacing: Tokens.Space.s10) {
            HStack(spacing: Tokens.Space.s4) {
                Text(name).scaledFont(12, weight: .medium)
                if TerminalRestore.isModified(stored: stored, default: nil) {
                    Button { stored = nil } label: {
                        Glyph(.rotate, size: 12, bold: true).foregroundStyle(pieceTheme.accentInk(scheme)).frame(width: 22, height: 22).contentShape(Circle())
                    }
                    .buttonStyle(.plain).accessibilityLabel(Copy.pieceRestoreRow(title: name))
                }
            }
            TerminalColorDiscs(stored: $stored, theme: theme).accessibilityElement(children: .contain).accessibilityLabel(name)
        }
        .padding(Tokens.Space.s12)
    }
}
