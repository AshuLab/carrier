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

/// The choices of the row's second step.
private func choices(_ row: PaletteRow) -> [PaletteRow] {
    guard case .list(let rows)? = row.step?.content else { return [] }
    return rows
}

/// The groups each choice asked for, in the order of the second step ("standalone" for none).
private func asked(_ row: PaletteRow) -> [String] {
    choices(row).map { choice in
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
    #expect(rows[0].step == nil)
    var asked: [UUID?] = []
    rows[0].run(PaletteContext(shell: WindowShell(), showSettings: { _, _ in }, newTerminal: { asked.append($0) }))
    #expect(asked.count == 1 && asked[0] == nil)
}

@Test func withGroupsNewTerminalHasAStepWithStandaloneThenEachGroupInTheOrderOfTheList() {
    let row = listed(groups: [work, infra])[0]
    #expect(choices(row).map(\.title) == ["Standalone", "Work", "Infra"])
    #expect(choices(row).map(\.kind) == [nil, nil, nil])
    #expect(asked(row) == ["standalone", work.id.uuidString, infra.id.uuidString])
}

@Test func theGroupLastUsedComesFirstAmongTheGroupsAndIsTagged() {
    let row = listed(groups: [work, infra], last: infra.id)[0]
    #expect(choices(row).map(\.title) == ["Standalone", "Infra", "Work"])
    #expect(choices(row).map(\.kind) == [nil, "Last used", nil])
    #expect(asked(row) == ["standalone", infra.id.uuidString, work.id.uuidString])
    // a group that is gone is not tagged
    #expect(choices(listed(groups: [work], last: UUID())[0]).map(\.kind) == [nil, nil])
}

@Test func theStepIsNarrowedByTypingAndIsInSpanish() {
    let row = listed(groups: [work, infra], last: infra.id, spanish)[0]
    #expect(row.title == "Nueva terminal")
    #expect(choices(row).map(\.title) == ["Independiente", "Infra", "Work"])
    #expect(choices(row).map(\.kind) == [nil, "Último usado", nil])
    #expect(row.step?.field == "¿Dónde abrir la terminal?")
    #expect(paletteNarrow(choices(row), "wor").map(\.title) == ["Work"])
}
