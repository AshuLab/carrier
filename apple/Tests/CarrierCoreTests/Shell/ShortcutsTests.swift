import Foundation
import Testing
@testable import CarrierCore

private func freshTable() -> (ShortcutTable, UserDefaults) {
    let suite = "shortcuts-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defaults.removePersistentDomain(forName: suite)
    return (ShortcutTable(defaults: defaults), defaults)
}

@Test func clearingLeavesNoCombinationAndGoingBackToTheDefaultKeepsNoOverride() {
    let (table, defaults) = freshTable()
    table.set(nil, for: .search)
    #expect(table.combo(for: .search) == nil && table.isDefault(.search) == false)
    table.set(ShortcutCommand.search.defaultCombo, for: .search)
    #expect(table.combo(for: .search)?.text == "⌘F" && table.isDefault(.search))
    #expect((defaults.dictionary(forKey: Preference.keybindings.name) ?? [:]).isEmpty)
}

@Test func aBadSavedValueReadsAsTheDefault() {
    let (table, defaults) = freshTable()
    defaults.set(["home": "garbage", "search": "0:f", "carrier": "1:"], forKey: Preference.keybindings.name)
    #expect(table.combo(for: .sessions)?.text == "⌘2")
    #expect(table.combo(for: .search)?.text == "⌘F")
    #expect(table.combo(for: .carrier)?.text == "⌘4")
}

@Test func aCombinationAnotherActionHasIsAClash() {
    let (table, _) = freshTable()
    let notes = KeyCombo(key: "2", modifiers: .command)!
    #expect(table.clash(of: notes, for: .search) == .sessions)
    #expect(table.clash(of: notes, for: .sessions) == nil)
    #expect(table.clash(of: KeyCombo(key: "9", modifiers: .command)!, for: .sessions) == nil)
    // a clash is flagged and kept: the first action of the table runs
    table.set(notes, for: .search)
    #expect(table.command(for: notes) == .sessions)
    // a cleared action has no combination to clash with
    table.set(nil, for: .sessions)
    #expect(table.clash(of: notes, for: .sessions) == .search)
}

@Test func combosChangeWhenACombinationDoes() {
    let (table, _) = freshTable()
    let before = table.combos
    table.set(KeyCombo(key: "k", modifiers: .command), for: .sessions)
    #expect(table.combos != before)
}

@Test func theCarrierControlsHaveNoCombinationUntilThePersonGivesOne() {
    let (table, defaults) = freshTable()
    let controls: [ShortcutCommand] = [.startOrStop, .pauseOrResume, .checkNow]
    #expect(ShortcutCommand.allCases.filter { $0.group == .carrier } == controls)
    #expect(controls.allSatisfy { table.combo(for: $0) == nil && $0.defaultCombo == nil && $0.action == nil && table.isDefault($0) })
    let own = KeyCombo(key: "p", modifiers: [.command, .option])!
    table.set(own, for: .pauseOrResume)
    #expect(ShortcutTable(defaults: defaults).combo(for: .pauseOrResume) == own)
    #expect(table.command(for: own) == .pauseOrResume && table.isDefault(.pauseOrResume) == false)
    // the window's key monitor leaves it to the menu
    #expect(shortcutAction(key: "p", modifiers: [.command, .option], in: table) == nil)
    table.set(nil, for: .pauseOrResume)
    #expect(table.isDefault(.pauseOrResume))
}

@Test func theKeysOfTheSystemMenusAreReservedAndSpecialKeysAreNotCombinations() {
    for key in ["c", "v", "x", "a", "z", "q", "w", ","] { #expect(KeyCombo(key: key, modifiers: .command)?.isReserved == true) }
    #expect(KeyCombo(key: "z", modifiers: [.command, .shift])?.isReserved == true)
    #expect(KeyCombo(key: "c", modifiers: [.command, .shift])?.isReserved == false)
    #expect(KeyCombo(key: "l", modifiers: .command)?.isReserved == false)
    // the left and right arrows and a function key come as private characters
    #expect(KeyCombo(key: "\u{F702}", modifiers: .command) == nil && KeyCombo(key: "\u{F704}", modifiers: .command) == nil)
    #expect(KeyCombo(key: KeyCombo.downArrow, modifiers: .command)?.text == "⌘↓")
    #expect(KeyCombo(key: KeyCombo.upArrow, modifiers: [.command, .option])?.text == "⌥⌘↑")
}

@Test func optionCommandNStartsAScratchSessionAndCommandNStillStartsASession() {
    let (table, _) = freshTable()
    #expect(ShortcutCommand.newScratch.defaultCombo?.text == "⌥⌘N" && ShortcutCommand.newScratch.group == .sessions)
    #expect(ShortcutCommand.newScratch.action == .newScratch && ShortcutCommand.newScratch.title(bundle: Copy.bundle("en"), locale: Locale(identifier: "en")) == "New scratch session")
    #expect(shortcutAction(key: "n", modifiers: [.command, .option], in: table) == .newScratch)
    #expect(shortcutAction(key: "N", modifiers: [.command, .option], in: table) == .newScratch)
    #expect(shortcutAction(key: "n", modifiers: .command, in: table) == .select(.newSession))
    #expect(table.command(for: KeyCombo(key: "n", modifiers: .command)!) == .newSession)
    #expect(KeyCombo(key: "n", modifiers: [.command, .option])?.isReserved == false)
}

@Test func noTwoActionsOfTheTableShareADefaultCombination() {
    let (table, _) = freshTable()
    let texts = ShortcutCommand.allCases.compactMap { $0.defaultCombo?.text }
    #expect(Set(texts).count == texts.count)
    for command in ShortcutCommand.allCases {
        guard let combo = table.combo(for: command) else { continue }
        #expect(table.clash(of: combo, for: command) == nil && table.command(for: combo) == command, "\(command)")
    }
}

@Test func tabIsAShortcutOfTheMessageBoxsListAlone() throws {
    let tab = try #require(KeyCombo(key: "\t", modifiers: []))
    // with ⇧ the keyboard reports another character
    let back = try #require(KeyCombo(key: "\u{19}", modifiers: .shift))
    #expect(tab.text == "⇥" && back.text == "⇧⇥" && KeyCombo(stored: back.stored) == back)
    #expect(ShortcutCommand.takeSuggestion.defaultCombo == tab && ShortcutCommand.nextSuggestionTab.defaultCombo == back)
    #expect(ShortcutCommand.allCases.filter { $0.takes(tab) } == [.takeSuggestion, .nextSuggestionTab])
    // the window leaves both to the box
    #expect(shortcutAction(key: "\t", modifiers: [], in: freshTable().0) == nil)
    #expect(KeyCombo(key: "j", modifiers: []) == nil && KeyCombo(key: "j", modifiers: .shift) == nil)
}
