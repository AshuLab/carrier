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

@Test func withNoAgentChosenAnywhereThePlanSaysTheFirstThatCanWorkAsSettingsDoes() {
    func agent(_ language: Language) -> String? {
        var bare = input(language)
        bare.sessionDefaults = [:]
        let row = paletteRows("", input: bare, sources: [newSessionSource])[0]
        guard case .list(let rows)? = row.step?.content, case .message(let message)? = rows.first(where: { $0.title == "docs-site" })?.step?.content else { return nil }
        return message.plan.first { $0.label == Copy.paletteLineAgent(bundle: language.bundle, locale: language.locale) }?.value
    }
    #expect(agent(english) == "First that can work")
    #expect(agent(spanish) == Copy.sessionsSettingsFirstProviderShort(bundle: spanish.bundle, locale: spanish.locale))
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

@Test func aProjectOfAnotherHostStartsWithThatHostsDefaultsAndNotThisMacs() {
    var other = input()
    other.projects = [PaletteProject(host: "studio", hostName: "Studio", path: "/srv/api", name: "api", sessions: 0), PaletteProject(host: "build", hostName: "Build", path: "/srv/web", name: "web", sessions: 0)]
    other.sessionDefaults["studio"] = SessionsDefaults(start: NewSessionStart(agent: "codex"), workIn: .newWorktree)
    guard case .list(let rows)? = paletteRows("", input: other, sources: [newSessionSource])[0].step?.content else { Issue.record("no projects"); return }
    func plan(_ title: String) -> [String] {
        guard case .message(let message)? = rows.first(where: { $0.title == title })?.step?.content else { return [] }
        return message.plan.dropFirst().map { "\($0.label): \($0.value)" }
    }
    #expect(plan("api") == ["Agent: codex", "Works in: A new worktree"])
    // a host the palette has not read yet has the built-in defaults, not another host's
    #expect(plan("web") == ["Agent: First that can work", "Works in: The base folder"])
}

@Test func theFirstMessageStepOpensTheDraftWithTheProjectChosen() {
    var opened: [String] = []
    let context = PaletteContext(shell: WindowShell(), showSettings: { _, _ in }, startNewSession: { path, host in opened.append("\(host)|\(path)") })
    let step = projectRows().first { $0.title == "carrier" }?.step
    #expect(step?.field == "First message…")
    guard case .message(let message)? = step?.content else { Issue.record("no message step"); return }
    message.openDraft(context)
    #expect(opened == ["this-mac|/tmp/code/carrier"])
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

@Test func theStepCommandReturnLeadsToStartsTheSessionInTheProjectOfTheRow() async {
    var asked: [[String]] = []
    let key = SessionKey(host: "this-mac", id: "abc")
    let context = PaletteContext(shell: WindowShell(), showSettings: { _, _ in }, startSession: { folder, _, text in asked.append([folder, text]); return .started(key) })
    guard case .message(let message)? = projectListRows().first(where: { $0.title == "docs-site" })?.create?.content else { Issue.record("no first message step"); return }
    #expect(message.plan.first?.value == "docs-site" && message.plan[1].value == "claude")
    #expect(await message.send(context, "hello") == .started(key))
    #expect(asked == [["/tmp/code/docs-site", "hello"]])
}

@Test func commandReturnIsOnlyOnAProjectRowAndNotOnOneHiddenFromNewSession() {
    // a project hidden in the Projects list is not in the New session picker, so ⌘↵ does not start a session in it
    #expect(projectListRows().map { [$0.title: $0.create != nil] }.reduce(into: [:]) { $0.merge($1) { $1 } } == ["carrier": true, "infra": true, "docs-site": true, "old": false, "notes": true])
    // no other row of the list leads anywhere with ⌘↵
    let others = paletteRows("", input: input(), sources: paletteSources).filter { $0.id.hasPrefix("project.") == false }
    #expect(others.isEmpty == false && others.allSatisfy { $0.create == nil })
}

@Test func commandReturnOnAProjectRowIsTheSameInSpanish() {
    guard case .message(let message)? = projectListRows(spanish).first(where: { $0.title == "carrier" })?.create?.content else { Issue.record("no first message step"); return }
    #expect(message.plan.first?.label == "Proyecto" && message.titleWithText == "Inicia una sesión")
}

@Test func theFooterHintForCommandReturnIsInEnglishAndSpanish() {
    #expect(Copy.paletteCreateHint(bundle: english.bundle, locale: english.locale) == "⌘↵ to start a session · esc to close")
    #expect(Copy.paletteCreateHint(bundle: spanish.bundle, locale: spanish.locale) == "⌘↵ para iniciar una sesión · esc para cerrar")
}
