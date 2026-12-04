import Foundation
import Testing

@testable import CarrierCore

private typealias Language = (bundle: Bundle, locale: Locale)

private let day: TimeInterval = 86_400
private let projects = [
    PaletteProject(path: "/tmp/code/carrier", name: "carrier", sessions: 3, lastActive: Date(timeIntervalSince1970: day), defaults: ProjectDefaults(agent: "codex", workIn: .newWorktree)),
    PaletteProject(path: "/tmp/code/infra", name: "infra", sessions: 0),
    PaletteProject(path: "/tmp/code/docs-site", name: "docs-site", sessions: 1, lastActive: Date(timeIntervalSince1970: 5 * day)),
    PaletteProject(path: "/tmp/code/old", name: "old", sessions: 0, lastActive: Date(timeIntervalSince1970: 9 * day), hidden: true),
    PaletteProject(path: "/tmp/notes", name: "notes", sessions: 0, defaults: ProjectDefaults(workIn: .newWorktree), isGit: false),
]

private func input(_ language: Language = english) -> PaletteInput {
    var input = PaletteInput(bundle: language.bundle, locale: language.locale)
    input.projects = projects
    input.defaultAgent = "claude"
    input.defaultWorkIn = .baseFolder
    return input
}

private func newSessionRow(_ language: Language = english) -> PaletteRow {
    paletteRows("", input: input(language), sources: [newSessionSource])[0]
}

private func projectRows(_ language: Language = english) -> [PaletteRow] {
    guard case .list(let rows)? = newSessionRow(language).step?.content else { return [] }
    return rows
}

@Test func newSessionIsListedWithItsKeyAndOpensAStepInsteadOfRunning() {
    let row = newSessionRow()
    #expect(row.title == "New session" && row.key == "⌘N" && row.step != nil)
    #expect(newSessionRow(spanish).title == "Nueva sesión")
    #expect(paletteRows("new ses", input: input(), sources: [newSessionSource]).map(\.id) == ["create.newSession"])
}

@Test func theProjectsComeLastUsedFirstTaggedAndWithoutTheHiddenOnes() {
    let rows = projectRows()
    #expect(rows.map(\.title) == ["docs-site", "carrier", "infra", "notes"])
    #expect(rows.map(\.kind) == ["Last used", nil, nil, nil])
    #expect(projectRows(spanish).first?.kind == "Último usado")
    // typing narrows them as in the first list
    #expect(paletteNarrow(rows, "infr").map(\.title) == ["infra"])
}

@Test func aProjectOpensTheFirstMessageWithThePlanItsDefaultsGive() {
    func plan(_ title: String, _ language: Language = english) -> [String] {
        guard case .message(let message)? = projectRows(language).first(where: { $0.title == title })?.step?.content else { return [] }
        return message.plan.map { "\($0.label): \($0.value)" }
    }
    #expect(plan("carrier") == ["Project: carrier", "Agent: codex", "Works in: A new worktree"])
    #expect(plan("docs-site") == ["Project: docs-site", "Agent: claude", "Works in: The base folder"])
    // a folder that is not a repository has no worktree
    #expect(plan("notes").last == "Works in: The base folder")
    #expect(plan("carrier", spanish).first == "Proyecto: carrier")
}

@Test func theFirstMessageStepOpensTheDraftWithTheProjectChosen() {
    var opened: [String] = []
    let context = PaletteContext(shell: WindowShell(), showSettings: { _, _ in }, startNewSession: { opened.append($0) })
    let step = projectRows().first { $0.title == "carrier" }?.step
    #expect(step?.field == "First message…")
    guard case .message(let message)? = step?.content else { Issue.record("no message step"); return }
    message.openDraft(context)
    #expect(opened == ["/tmp/code/carrier"])
}

@Test func theFirstMessageStepSendsTheTextForTheProjectAndGivesBackWhatTheDraftSaid() async {
    var asked: [[String]] = []
    var answer = PaletteStart.started("abc")
    let context = PaletteContext(shell: WindowShell(), showSettings: { _, _ in }, startSession: { folder, text in asked.append([folder, text]); return answer })
    guard case .message(let message)? = projectRows().first(where: { $0.title == "carrier" })?.step?.content else { Issue.record("no message step"); return }
    #expect(await message.send(context, "fix it") == .started("abc"))
    answer = .refused("Restart the host")
    #expect(await message.send(context, "again") == .refused("Restart the host"))
    #expect(asked == [["/tmp/code/carrier", "fix it"], ["/tmp/code/carrier", "again"]])
    #expect(message.title == "Opens the draft" && message.titleWithText == "Starts a session" && message.starting == "Starting the session…")
    guard case .message(let spanishMessage)? = projectRows(spanish).first?.step?.content else { Issue.record("no message step"); return }
    #expect(spanishMessage.titleWithText == "Inicia una sesión" && spanishMessage.starting == "Iniciando la sesión…")
}
