import Foundation
import Testing

@testable import CarrierCore

private typealias Language = (bundle: Bundle, locale: Locale)

private let work = TerminalGroup(id: UUID(), name: "Work", color: "blue", collapsed: false)
private let infra = TerminalGroup(id: UUID(), name: "Infra", color: "red", collapsed: true)

private func listed(
    groups: [TerminalGroup], last: UUID? = nil, _ language: Language = english
) -> [PaletteRow] {
    var input = PaletteInput(
        bundle: language.bundle, locale: language.locale, terminals: groups.map { TerminalSidebarSection(part: .group, group: $0, terminals: []) })
    input.lastTerminalGroup = last
    return paletteRows("", input: input, sources: [newTerminalSource])
}

/// The groups each choice asked for, in the order of the second step ("standalone" for none).
private func asked(_ row: PaletteRow) -> [String] {
    (row.choices ?? []).map { choice in
        var asked = "none"
        let context = PaletteContext(shell: WindowShell(), showSettings: { _, _ in }, newTerminal: { asked = $0?.uuidString ?? "standalone" })
        choice.run(context)
        return asked
    }
}

@Test func withNoGroupsNewTerminalHasNoSecondStepAndAsksForAStandaloneTerminal() {
    let rows = listed(groups: [])
    #expect(rows.map(\.title) == ["New terminal"])
    #expect(rows[0].key == "⌥⌘T")
    #expect(rows[0].choices == nil)
    var asked: [UUID?] = []
    rows[0].run(PaletteContext(shell: WindowShell(), showSettings: { _, _ in }, newTerminal: { asked.append($0) }))
    #expect(asked.count == 1 && asked[0] == nil)
}

@Test func withGroupsNewTerminalHasAStepWithStandaloneThenEachGroupInTheOrderOfTheList() {
    let row = listed(groups: [work, infra])[0]
    #expect(row.choices?.map(\.title) == ["Standalone", "Work", "Infra"])
    #expect(row.choices?.map(\.kind) == [nil, nil, nil])
    #expect(asked(row) == ["standalone", work.id.uuidString, infra.id.uuidString])
}

@Test func theGroupLastUsedComesFirstAmongTheGroupsAndIsTagged() {
    let row = listed(groups: [work, infra], last: infra.id)[0]
    #expect(row.choices?.map(\.title) == ["Standalone", "Infra", "Work"])
    #expect(row.choices?.map(\.kind) == [nil, "Last used", nil])
    #expect(asked(row) == ["standalone", infra.id.uuidString, work.id.uuidString])
    // a group that is gone is not tagged
    #expect(listed(groups: [work], last: UUID())[0].choices?.map(\.kind) == [nil, nil])
}

@Test func theStepIsNarrowedByTypingAndIsInSpanish() {
    let row = listed(groups: [work, infra], last: infra.id, spanish)[0]
    #expect(row.title == "Nueva terminal")
    #expect(row.choices?.map(\.title) == ["Independiente", "Infra", "Work"])
    #expect(row.choices?.map(\.kind) == [nil, "Último usado", nil])
    #expect(row.choicesPrompt == "¿Dónde abrir la terminal?")
    #expect(paletteNarrow("wor", row.choices ?? []).map(\.title) == ["Work"])
}
