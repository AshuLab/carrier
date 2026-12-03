import Foundation
import Testing

@testable import CarrierCore

private func freshTable() -> ShortcutTable {
    let suite = "palette-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defaults.removePersistentDomain(forName: suite)
    return ShortcutTable(defaults: defaults)
}

private typealias Language = (bundle: Bundle, locale: Locale)

private func input(_ language: Language, table: ShortcutTable = freshTable()) -> PaletteInput {
    PaletteInput(table: table, bundle: language.bundle, locale: language.locale)
}

/// What the palette lists for `query` from the views (the other groups have tests of their own).
private func listed(_ query: String, _ language: Language = english, table: ShortcutTable = freshTable()) -> [PaletteRow] {
    paletteRows(query, input: input(language, table: table), sources: [viewsSource])
}

/// A group of the fixtures, to see how the model merges and how a word matches rows the views do not have.
private func source(_ order: Int, _ titles: [String]) -> PaletteSource {
    PaletteSource(order: order) { _ in titles.map { PaletteRow(id: "fixture.\($0)", icon: .bolt, title: $0, run: { _ in }) } }
}

@Test func theBoxEmptyListsTheSevenViewsInOrderWithTheKeysTheyHaveToday() {
    let rows = listed("")
    #expect(rows.map(\.title) == ["Home", "Sessions", "Terminal", "Carrier", "Archive", "Usage", "Settings"])
    #expect(rows.map(\.key) == ["⌘1", "⌘2", "⌘3", "⌘4", "⌘5", nil, "⌘,"])
    #expect(rows.map(\.id) == ["view.home", "view.sessions", "view.terminal", "view.carrier", "view.archive", "view.usage", "view.settings"])
    // spaces alone are an empty box too
    #expect(listed("   ").count == 7)
}

@Test func theViewsAreNamedInSpanishAndKeepTheirIdsAndKeys() {
    let rows = listed("", spanish)
    #expect(rows.map(\.title) == ["Inicio", "Sesiones", "Terminal", "Carrier", "Archivadas", "Uso", "Ajustes"])
    #expect(rows.map(\.id) == listed("").map(\.id))
    #expect(rows.map(\.key) == listed("").map(\.key))
}

@Test func aKeyThePersonMovedIsTheOneTheRowShowsAndAClearedOneShowsNone() {
    let table = freshTable()
    table.set(KeyCombo(key: "h", modifiers: [.command, .option]), for: .home)
    table.set(nil, for: .archive)
    let rows = listed("", table: table)
    #expect(rows.first { $0.id == "view.home" }?.key == "⌥⌘H")
    #expect(rows.first { $0.id == "view.archive" }?.key == nil)
    #expect(rows.first { $0.id == "view.sessions" }?.key == "⌘2")
}

@Test func typingNarrowsTheListInEachLanguage() {
    #expect(listed("home").map(\.title) == ["Home"])
    #expect(listed("TERM").map(\.title) == ["Terminal"])
    #expect(listed("zzz").isEmpty)
    #expect(listed("inicio", spanish).map(\.title) == ["Inicio"])
    // accents and case do not matter, and a word that is the other language's finds nothing
    #expect(listed("ÍNI", spanish).map(\.title) == ["Inicio"])
    #expect(listed("ajus", spanish).map(\.title) == ["Ajustes"])
    #expect(listed("settings", spanish).isEmpty)
    // every word has to match
    #expect(listed("sess ion").map(\.title) == ["Sessions"])
    #expect(listed("sess zzz").isEmpty)
}

@Test func aWordThatIsPartOfATitleRanksBeforeOneThatIsInsideIt() {
    let rows = paletteRows("ar", input: input(english), sources: [source(1, ["Share", "Go to archive", "Archive"])])
    #expect(rows.map(\.title) == ["Archive", "Go to archive", "Share"])
    // as good as another, a row keeps the place of its list
    #expect(paletteRows("sh", input: input(english), sources: [source(1, ["Show", "Shape"])]).map(\.title) == ["Show", "Shape"])
}

@Test func theLettersOfAWordInOrderMatchOnlyFromThreeLettersAndWhenTheyStayClose() {
    // three letters in order in "Home": the first and last are 3 apart, inside twice the word length (6)
    #expect(paletteScore("hme", in: "Home") == 0)
    #expect(paletteScore("hoe", in: "Home") == 0)
    // a three-letter word is enough
    #expect(paletteScore("trm", in: "Terminal") == 0)
    // two letters apart are not a match unless they are together
    #expect(paletteScore("tm", in: "Terminal") == nil)
    #expect(paletteScore("te", in: "Terminal") == 3)
    // too loose: "home" is in "Switch to the light theme", but its letters are 19 apart
    #expect(paletteScore("home", in: "Switch to the light theme") == nil)
    // exactly twice its length apart is still a match, one more is not
    #expect(paletteScore("abc", in: "a1b3c") == 0)
    #expect(paletteScore("abc", in: "a1b345c") == 0)
    #expect(paletteScore("abc", in: "a1b3456c") == nil)
    #expect(paletteScore("abc", in: "a1b") == nil)
    // a first letter that is too far from the rest is not the only one: a later one can be close
    #expect(paletteScore("abc", in: "a1234567ab3c") == 0)
}

@Test func aWordThatMatchesTooLooselyDoesNotListTheRow() {
    let rows = paletteRows("home", input: input(english), sources: [source(1, ["Switch to the light theme", "Home"])])
    #expect(rows.map(\.title) == ["Home"])
    // the same letters closer together do match
    #expect(paletteRows("tth", input: input(english), sources: [source(1, ["Switch to the light theme"])]).count == 1)
}

@Test func theGroupsAreMergedInTheOrderTheyAskForWhereverTheyAreListed() {
    let late = source(30, ["Late"]), early = source(5, ["Early"]), middle = source(10, ["Middle one", "Middle two"])
    #expect(paletteRows("", input: input(english), sources: [late, early, middle]).map(\.title) == ["Early", "Middle one", "Middle two", "Late"])
    #expect(paletteRows("", input: input(english), sources: []).isEmpty)
    // the views are one of them, so another group is added without touching it
    let both = paletteRows("", input: input(english), sources: [viewsSource, source(20, ["Other"])]).map(\.title)
    #expect(both == ["Home", "Sessions", "Terminal", "Carrier", "Archive", "Usage", "Settings", "Other"])
}

@Test func pickingAViewSelectsItAndSettingsOpensTheWindow() {
    let shell = WindowShell()
    var settings: [(SettingsPage?, SettingsPlace?)] = []
    let context = PaletteContext(shell: shell, showSettings: { settings.append(($0, $1)) })
    for (id, selection) in [("view.sessions", Selection.sessions), ("view.terminal", .terminals), ("view.carrier", .carrier), ("view.archive", .archive), ("view.usage", .usage), ("view.home", .home)] {
        listed("").first { $0.id == id }?.run(context)
        #expect(shell.selection == selection)
    }
    #expect(settings.isEmpty)
    listed("").first { $0.id == "view.settings" }?.run(context)
    #expect(settings.count == 1 && settings[0].0 == nil && settings[0].1 == nil)
    #expect(shell.selection == .home)
}
