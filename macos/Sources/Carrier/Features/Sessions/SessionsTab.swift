import CarrierCore
import CarrierUI
import SwiftUI

/// The Sessions tab: what a new session starts with and where it opens, when an idle one sleeps, and the two ages of the session clock and the two of a scratch session (each a number of days or Never), whose footers say in dates what they do to a session left alone from today. All of it is `sessions.json` of This Mac's server (ADR 0080):
/// read through the host (`getSessionsSettings`) and changed as it is made through `editSessionsSettings` (over the sessions service's socket, or `carrier config` when the host does not answer), which writes the file; the host reads it each pass, so nothing is restarted.
/// Reset writes the defaults.
struct SessionsTabView: View {
    @State private var saved = SessionAges()
    @State private var draft = SessionAges()
    @State private var scratchSaved = SessionAges.scratchDefaults
    @State private var scratchDraft = SessionAges.scratchDefaults
    /// `worktreeStart` of sessions.json, as the file says
    @State private var start = defaultWorktreeStart
    /// `newSession` of sessions.json, as the file says: what a new session opens with and where it works
    @State private var newSession = NewSessionChoice()
    /// `idleCloseMinutes` of sessions.json, as the file says
    @State private var idle = defaultIdleClose
    /// `instructions` of sessions.json, as it is being written
    @State private var instructions = ""
    /// what the file has of them
    @State private var sentInstructions = ""
    /// the host has the setting: an older one's `sessions.json` refuses the key
    @State private var offersInstructions = false
    /// fields whose text is not a number yet
    @State private var unparsable: Set<String> = []
    /// why the last request failed, and the group that made it (nil when the file could not be read)
    @State private var failure: (group: Group?, words: String)?
    /// what the last request was sent with, so a field that was changed is sent and one that is back to it is not
    @State private var sentStart = defaultWorktreeStart
    @State private var sentIdle = defaultIdleClose
    @State private var sentNewSession = NewSessionChoice()
    /// the request in flight; the next one waits for it, so two changes never write the file at once
    @State private var saving: Task<Void, Never>?
    private let host = HostConnections.shared.thisMac.client.launching(config: .app)
    /// sessions.json could not be read: the ages cannot be changed until it can
    @State private var unreadable = false
    private let catalog = ModelCatalog.thisMac

    private enum Group { case newSessions, instructions, idle, ages, scratchAges }

    /// What a new session opens with and where it works: the two changes the person makes in this group, written together.
    private struct NewSessionChoice: Equatable {
        var start = NewSessionStart()
        var workIn = WorkIn.baseFolder
    }

    private var startAccounts: [PickerAccount] { startPickerAccounts(catalog) }

    private var startAccessScales: [OptionScale] { accessScalesOfStart(catalog: catalog, agent: newSession.start.agent, access: newSession.start.access) }

    private var unparsableFields: Set<SessionAgeField> { Set(unparsable.compactMap { ["archive": .archive, "delete": .delete][$0] }) }

    private var scratchUnparsableFields: Set<SessionAgeField> { Set(unparsable.compactMap { ["scratch-archive": .archive, "scratch-delete": .delete][$0] }) }

    private var problems: [SessionAgeField: String] { sessionAgeProblems(draft, unparsable: unparsableFields) }

    private var scratchProblems: [SessionAgeField: String] { sessionAgeProblems(scratchDraft, unparsable: scratchUnparsableFields) }

    var body: some View {
        SettingsPageBody(reset: reset) {
            if unreadable, let failure {
                SettingsGroup(title: "", card: false) { AlertView(.warning, line: failure.words) }
            }
            SettingsGroup(
                id: "new-sessions", title: Copy.sessionsSettingsNewSessions(),
                footer: Copy.sessionsSettingsNewSessionsFooter()
            ) {
                SettingsTabRow(id: "starts-with", title: Copy.sessionsSettingsStartsWith(), detail: Copy.sessionsSettingsStartsWithDetail(), first: true) {
                    ModelPickerButton(
                        provider: newSession.start.agent.isEmpty ? nil : newSession.start.agent, model: newSession.start.model.isEmpty ? nil : newSession.start.model, effort: newSession.start.effort,
                        accounts: startAccounts, catalog: catalog, showsAccess: false, accessScales: startAccessScales,
                        chooseAccess: { option, value in newSession.start.access[option] = value },
                        effortFallback: (label: Copy.sessionsSettingsEffortOwn(), detail: Copy.sessionsSettingsEffortOwnDetail()), allowsDefaultModel: true,
                        noneTitle: Copy.sessionsSettingsFirstProvider(), placeholder: Copy.sessionsSettingsFirstProviderShort()
                    ) { pick in
                        switch pick {
                        case .account(let agent, let model): newSession.start.agent = agent; newSession.start.model = model ?? ""
                        case .effort(let level): newSession.start.effort = level
                        case .none: newSession.start = NewSessionStart()
                        case .inherit: break
                        }
                    }
                    .task { await catalog.load() }
                    .disabled(unreadable)
                }
                SettingsTabRow(id: "work-in", title: Copy.sessionsSettingsWorkIn(), detail: Copy.sessionsSettingsWorkInDetail()) {
                    ChoicePopUp(label: Copy.sessionsSettingsWorkIn(), options: WorkIn.allCases.map { (value: $0, title: $0.title()) }, selection: $newSession.workIn)
                        .disabled(unreadable)
                }
                let startOff = worktreeStartOffReason(workIn: newSession.workIn)
                SettingsTabRow(id: "start-from", title: Copy.sessionsSettingsStartFrom(), detail: startOff ?? Copy.sessionsSettingsStartFromDetail()) {
                    ChoicePopUp(label: Copy.sessionsSettingsStartFrom(), options: WorktreeStart.allCases.map { (value: $0, title: $0.title()) }, selection: $start)
                        .disabled(startOff != nil || unreadable)
                }
                .foregroundStyle(startOff == nil ? Color.primary : Color.secondary)
            }
            .problem(failed(.newSessions))
            if offersInstructions {
                SessionsInstructionsGroup(text: $instructions, saved: instructions == sentInstructions, disabled: unreadable, failure: failed(.instructions), save: saveInstructions)
            }
            SettingsGroup(
                id: "idle-sessions", title: Copy.sessionsSettingsIdleSessions(),
                footer: Copy.sessionsSettingsIdleFooter()
            ) {
                SettingsTabRow(id: "sleep-after", title: Copy.sessionsSettingsSleepAfter(), detail: Copy.sessionsSettingsSleepAfterDetail(), first: true) {
                    ChoicePopUp(label: Copy.sessionsSettingsSleepAfter(), options: IdleClose.allCases.map { (value: $0, title: $0.title()) }, selection: $idle)
                        .disabled(unreadable)
                }
            }
            .problem(failed(.idle))
            SettingsGroup(
                id: "archive-and-delete", title: Copy.sessionsSettingsArchiveAndDelete(),
                footer: agesFooter
            ) {
                row(id: "archive-after", Copy.sessionsSettingsArchiveAfter(), Copy.sessionsSettingsArchiveAfterDetail(), .archive, off: nil, first: true, age: $draft.archive, fallback: defaultArchiveAfterDays)
                row(id: "delete-after", Copy.sessionsSettingsDeleteAfter(), Copy.sessionsSettingsDeleteAfterDetail(), .delete, off: deleteAgeOffReason(draft), age: $draft.delete, fallback: defaultDeleteAfterDays)
            }
            .problem(failed(.ages))
            // only for a host that has scratch sessions: an older one's `sessions.json` refuses their keys
            if HostConnections.shared.thisMacOffersScratch {
                SettingsGroup(id: "scratch-sessions", title: Copy.sessionsSettingsScratch(), footer: scratchFooter) {
                    row(id: "archive-after", Copy.sessionsSettingsArchiveAfter(), Copy.sessionsSettingsScratchArchiveAfterDetail(), .archive, off: nil, first: true, age: $scratchDraft.archive, fallback: defaultScratchArchiveAfterDays, scratch: true)
                    row(id: "delete-after", Copy.sessionsSettingsDeleteAfter(), Copy.sessionsSettingsScratchDeleteAfterDetail(), .delete, off: deleteAgeOffReason(scratchDraft), age: $scratchDraft.delete, fallback: defaultScratchDeleteAfterDays, scratch: true)
                }
                .problem(failed(.scratchAges))
            }
        }
        .task { await load() }
        .onChange(of: draft) { save() }
        .onChange(of: scratchDraft) { saveScratch() }
        .onChange(of: start) { saveStart() }
        .onChange(of: idle) { saveIdle() }
        .onChange(of: newSession) { saveNewSession() }
    }

    /// What the ages do from today, in dates, then what the clock leaves alone; only the first while nothing is archived.
    private var agesFooter: String {
        // with sessions.json unreadable the draft is only the defaults, not what the host will use
        let line = unreadable ? nil : sessionAgesLine(draft, today: Date(), unparsable: unparsableFields)
        let kept = draft.archive == .never ? nil : Copy.sessionsSettingsArchiveFooter()
        return [line, kept].compactMap { $0 }.joined(separator: " ")
    }

    /// The same in dates for a scratch session, then what deleting one takes.
    private var scratchFooter: String {
        let line = unreadable ? nil : sessionAgesLine(scratchDraft, today: Date(), unparsable: scratchUnparsableFields)
        return [line, Copy.sessionsSettingsScratchFooter()].compactMap { $0 }.joined(separator: " ")
    }

    private func failed(_ group: Group) -> String? { failure?.group == group ? failure?.words : nil }

    private func row(id: String, _ title: String, _ detail: String, _ field: SessionAgeField, off: String?, first: Bool = false, age: Binding<SessionAge>, fallback: Int, scratch: Bool = false) -> some View {
        let key = (scratch ? "scratch-" : "") + (field == .archive ? "archive" : "delete")
        let days = Binding(get: { if case .days(let days) = age.wrappedValue { days } else { fallback } }, set: { age.wrappedValue = .days($0) })
        return SettingsTabRow(id: id, title: title, detail: off ?? detail, first: first, problem: off == nil ? (scratch ? scratchProblems : problems)[field] : nil) {
            HStack(spacing: Tokens.Space.s10) {
                if age.wrappedValue != .never {
                    NumberField(key: key, value: days, unparsable: $unparsable, parse: { Int($0) }, format: { String($0) }, step: { $0 + $1 >= 1 ? $0 + $1 : nil })
                }
                ChoicePopUp(
                    label: title, options: [(value: false, title: Copy.sessionsSettingsDaysChoice()), (value: true, title: Copy.sessionsSettingsNever())],
                    selection: Binding(get: { age.wrappedValue == .never }, set: { never in
                        unparsable.remove(key)
                        age.wrappedValue = never ? .never : .days(fallback)
                    })
                )
            }
            .disabled(off != nil || unreadable)
        }
        .foregroundStyle(off == nil ? Color.primary : Color.secondary)
    }

    /// Every setting of the page goes back to its default when the host's settings can be read (each change is written by its own `save`). The person's instructions are their words, not a setting with a default: Reset leaves them.
    private func reset() {
        if unreadable == false {
            unparsable = []
            draft = SessionAges()
            scratchDraft = SessionAges.scratchDefaults
            start = defaultWorktreeStart
            idle = defaultIdleClose
            newSession = NewSessionChoice()
        }
    }

    /// Asks This Mac's server for its settings; one that does not answer leaves the page unreadable, and nothing is changed until it does.
    private func load() async {
        do {
            let read = try await host.sessionsSettings()
            saved = read.ages
            draft = saved
            scratchSaved = read.scratchAges
            scratchDraft = scratchSaved
            start = read.defaults.worktreeStart
            idle = read.idleClose
            // a text that is not saved yet is not written over
            if instructions == sentInstructions { instructions = read.instructions ?? "" }
            sentInstructions = read.instructions ?? ""
            offersInstructions = read.instructions != nil
            newSession = NewSessionChoice(start: read.defaults.start, workIn: read.defaults.workIn)
            (sentStart, sentIdle, sentNewSession) = (start, idle, newSession)
            SessionsDefaultsStore.shared.set(read.defaults, host: ServerChoice.thisMacID)
            failure = nil
            unreadable = false
        } catch {
            unreadable = true
            failure = (nil, Self.words(error, unreadable: true))
        }
    }

    /// Asks for the ages; nothing while a field is refused (its line says why).
    private func save() {
        guard draft != saved, problems.isEmpty else { return }
        saved = draft
        send(.ages(draft), from: .ages)
    }

    private func saveScratch() {
        guard scratchDraft != scratchSaved, scratchProblems.isEmpty else { return }
        scratchSaved = scratchDraft
        send(.scratchAges(scratchDraft), from: .scratchAges)
    }

    private func saveStart() {
        guard start != sentStart else { return }
        sentStart = start
        send(.worktreeStart(start), from: .newSessions)
    }

    private func saveInstructions() {
        guard unreadable == false, instructions != sentInstructions, sessionInstructionsLength(instructions) <= sessionInstructionsLimit else { return }
        let text = instructions
        // noted as saved only once it is: one that fails stays in the field and is sent again
        send(.instructions(text), from: .instructions) { sentInstructions = text }
    }

    private func saveNewSession() {
        guard newSession != sentNewSession else { return }
        sentNewSession = newSession
        send(.newSession(newSession.start, workIn: newSession.workIn), from: .newSessions)
    }

    private func saveIdle() {
        guard idle != sentIdle else { return }
        sentIdle = idle
        send(.idleClose(idle), from: .idle)
    }

    /// Sends the change after the one before it; when it is refused or fails, the rows go back to what the file says and its group says why.
    private func send(_ changes: SessionsSettingChanges, from group: Group, done: @escaping () -> Void = {}) {
        let before = saving
        saving = Task {
            await before?.value
            do {
                _ = try await host.editSessionsSettings(changes)
                // a new session's draft and the palette take what was written at once
                SessionsDefaultsStore.shared.set(SessionsDefaults(start: newSession.start, workIn: newSession.workIn, worktreeStart: start), host: ServerChoice.thisMacID)
                failure = nil
                done()
            } catch {
                FileHandle.standardError.write(Data("carrier: saving sessions.json failed: \(error)\n".utf8))
                let words = Self.words(error)
                await load()
                failure = (group, words)
            }
        }
    }

    private static func words(_ error: Error, unreadable: Bool = false) -> String {
        if case ControlError.remote(let refusal) = error { return refusal.shown() }
        return unreadable ? Copy.sessionsSettingsUnreadable(error: error.localizedDescription) : Copy.sessionsSettingsSaveFailed(error: error.localizedDescription)
    }
}


/// The providers the sessions service lists, the ones whose binary was found marked ready.
@MainActor func startPickerAccounts(_ catalog: ModelCatalog) -> [PickerAccount] {
    catalog.agents.map { PickerAccount(name: $0.name, harness: $0.harness, icon: providerIconName(harness: $0.harness), ready: $0.found) }
}

/// The access options of the provider a new session opens on (the first that can work when none is named), each at the value chosen (by option)
/// and else at the provider's own.
@MainActor func accessScalesOfStart(catalog: ModelCatalog, agent named: String, access chosen: [String: String]) -> [OptionScale] {
    _ = catalog.offers  // the offers are kept in the store; this is what refreshes the view when they arrive
    let agent = named.isEmpty ? catalog.agents.first { $0.found }?.name : named
    let options = agent.flatMap { AgentOfferStore.shared.offer($0, host: catalog.hostId)?.options } ?? []
    return composerMenu(options.map { option in
        guard let value = chosen[option.id], option.values.contains(where: { $0.id == value }) else { return option }
        return ChatOption(id: option.id, label: option.label, values: option.values, current: value)
    }).access
}
