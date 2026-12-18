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
    input.sessionDefaults = [ServerChoice.thisMacID: SessionsDefaults(start: NewSessionStart(agent: "claude"), workIn: .baseFolder)]
    return input
}

private func newSessionRow(_ language: Language = english) -> PaletteRow {
    paletteRows("", input: input(language), sources: [newSessionSource])[0]
}

private func projectRows(_ language: Language = english) -> [PaletteRow] {
    guard case .list(let rows)? = newSessionRow(language).step?.content else { return [] }
    return rows
}

@Test func theFirstMessageStepSendsTheTextForTheProjectAndGivesBackWhatTheDraftSaid() async {
    var asked: [[String]] = []
    let key = SessionKey(host: "this-mac", id: "abc")
    var answer = PaletteStart.started(key)
    let context = PaletteContext(shell: WindowShell(), showSettings: { _, _ in }, startSession: { folder, host, text in asked.append([host, folder, text]); return answer })
    guard case .message(let message)? = projectRows().first(where: { $0.title == "carrier" })?.step?.content else { Issue.record("no message step"); return }
    #expect(await message.send(context, "fix it") == .started(key))
    answer = .refused("Restart the host")
    #expect(await message.send(context, "again") == .refused("Restart the host"))
    #expect(asked == [["this-mac", "/tmp/code/carrier", "fix it"], ["this-mac", "/tmp/code/carrier", "again"]])
    #expect(message.title == "Opens the draft" && message.titleWithText == "Starts a session" && message.starting == "Starting the session…")
    guard case .message(let spanishMessage)? = projectRows(spanish).first?.step?.content else { Issue.record("no message step"); return }
    #expect(spanishMessage.titleWithText == "Inicia una sesión" && spanishMessage.starting == "Iniciando la sesión…")
}

// ⌘↵ on a project row of the first list goes straight to that project's first message (docs/macos/palette.md).

private func projectListRows(_ language: Language = english) -> [PaletteRow] {
    paletteRows("", input: input(language), sources: [settingsSource]).filter { $0.id.hasPrefix("project.") }
}

@Test func commandReturnOnAProjectRowLeadsToTheFirstMessageOfThatProjectAndReturnStillOpensItsPage() {
    var opened: [(SettingsPage?, SettingsPlace?)] = []
    var drafts: [String] = []
    let context = PaletteContext(shell: WindowShell(), showSettings: { opened.append(($0, $1)) }, startNewSession: { path, _ in drafts.append(path) })
    guard let row = projectListRows().first(where: { $0.title == "carrier" }) else { Issue.record("no project row"); return }
    // Return runs the row as before and opens no step
    #expect(row.step == nil)
    row.run(context)
    #expect(opened.count == 1 && opened[0].1 == SettingsPlace(.projects, path: ["/tmp/code/carrier"]))
    // ⌘↵ leads to the same step the project's row of New session opens: its field, its plan and the folder it carries
    guard let create = row.create, case .message(let message) = create.content else { Issue.record("no first message step"); return }
    #expect(create.field == "First message…")
    #expect(message.plan.map { "\($0.label): \($0.value)" } == ["Project: carrier", "Agent: codex", "Works in: A new worktree"])
    message.openDraft(context)
    #expect(drafts == ["/tmp/code/carrier"])
}

@Test func theFooterHintForCommandReturnIsInEnglishAndSpanish() {
    #expect(Copy.paletteCreateHint(bundle: english.bundle, locale: english.locale) == "⌘↵ to start a session · esc to close")
    #expect(Copy.paletteCreateHint(bundle: spanish.bundle, locale: spanish.locale) == "⌘↵ para iniciar una sesión · esc para cerrar")
}
