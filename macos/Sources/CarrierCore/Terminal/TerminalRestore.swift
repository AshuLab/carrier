import Foundation

/// What Settings › Terminal calls modified, restored and counted (docs/specs/terminal-settings-by-type.md): a row is modified when what is stored differs from its default
/// (`Preference.defaultValues`, from `design/preferences.json`), and restoring takes the stored value out, so the setting reads as its default again, or, for a colour, a
/// "same as" pop-up or an inherited slider, whose default is no stored value, follows again. Every value is the one user defaults hold, so a switch, a slider, a choice, a
/// pop-up, a colour, a text and an ordered list (a comma list, where the order is part of the text) are one rule.
public enum TerminalRestore {
    /// A value that user defaults hold: a number (a switch too) or a text. Numbers are equal to a billionth, which a slider's rounding to its step can leave.
    private enum Value: Equatable {
        case number(Double), text(String)

        init?(_ any: Any?) {
            switch any {
            case let number as NSNumber: self = .number(number.doubleValue)
            case let text as String: self = .text(text.trimmingCharacters(in: .whitespacesAndNewlines))
            default: return nil
            }
        }

        static func == (a: Value, b: Value) -> Bool {
            switch (a, b) {
            case let (.number(x), .number(y)): abs(x - y) < 1e-9
            case let (.text(x), .text(y)): x == y
            default: false
            }
        }
    }

    /// Whether `stored` differs from `fallback`. Nothing stored is not modified, whatever the default; no default (a colour, a "same as" pop-up, an inherited slider) is
    /// modified by any value but an empty text.
    public static func isModified(stored: Any?, default fallback: Any?) -> Bool {
        guard let stored else { return false }
        let value = Value(stored)
        guard let fallback = Value(fallback) else { return value != .text("") }
        return value != fallback
    }

    public static func isModified(key: String, in defaults: UserDefaults = .standard) -> Bool {
        isModified(stored: defaults.object(forKey: key), default: Preference.defaultValues[key])
    }

    /// A row is modified when any key it edits is: the rows that only list (each chip's) have none.
    public static func isModified(_ row: TerminalSettingsRow, in defaults: UserDefaults = .standard) -> Bool {
        row.keys.contains { isModified(key: $0, in: defaults) }
    }

    /// The row a view calls `id`, if the table has it.
    public static func row(id: String) -> TerminalSettingsRow? { rowsByID[id] }

    /// The palette's grid is one row to restore (its ↺ takes all sixteen back); the table has the sixteen, which are what a card counts and a swatch's popover restores one by one.
    public static let palette = TerminalSettingsRow(subsection: .ansiColors, id: "ansi-palette", keys: TerminalColorsSettings.paletteRows.map(\.key.name))

    private static let rowsByID = Dictionary((TerminalSettingsTable.rows + [palette]).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

    /// The number a card shows: the modified keys of `rows`, hidden and fine ones included, each of the 16 palette keys by itself.
    public static func count(of rows: [TerminalSettingsRow], in defaults: UserDefaults = .standard) -> Int {
        rows.flatMap(\.keys).filter { isModified(key: $0, in: defaults) }.count
    }

    public static func count(of screen: TerminalScreen, in defaults: UserDefaults = .standard) -> Int {
        count(of: TerminalSettingsTable.rows(of: screen), in: defaults)
    }

    /// The rows "Restore section" works on: those the screen shows, which are all of them but on a screen that `causes` hide (the find bar's only).
    public static func visibleRows(of screen: TerminalScreen, hidden causes: [TerminalHiddenCause]) -> [TerminalSettingsRow] {
        TerminalSettingsTable.rows(of: screen).filter { terminalRowIsVisible($0, hidden: causes) }
    }

    /// Takes the stored value of every key of `rows` out; the panes follow, as they do any change of a preference.
    public static func restore(_ rows: [TerminalSettingsRow], in defaults: UserDefaults = .standard) {
        for key in rows.flatMap(\.keys) { defaults.removeObject(forKey: key) }
    }
}
