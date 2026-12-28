import Foundation
import Testing

@testable import CarrierCore

// The phone's new session screen before its first message (`NewChat`), on the fixture servers of the iPhone app: the ways into it, moving it to another project, what sending makes of it and what is kept when the person leaves.

private func until(_ done: @escaping @MainActor () -> Bool) async -> Bool {
    for _ in 0..<6000 {
        if await done() { return true }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return false
}

@MainActor private func ready() async throws -> PhoneRig {
    let rig = try PhoneRig()
    _ = await until { rig.hosts.shown.filter { $0.reach.answers }.count == 2 }
    _ = await until { rig.hosts.shown.filter { $0.reach.answers }.allSatisfy { $0.offers != nil } }
    await rig.picker.refresh()
    return rig
}

/// What the screen does once it has a draft: reads the host, and the agent's options.
@MainActor private func load(_ chat: NewChat) async {
    await chat.draft?.load()
    await chat.draft?.loadOptions()
}

@MainActor private func unsent(_ rig: PhoneRig, on host: String) -> [NewSessionDraftRecord] {
    (rig.hosts.connection(for: host)?.sessions?.newDrafts ?? [])
}

@MainActor @Test func theMainServerIsTheFirstOfThePersonsListAndOnlyTheOthersAreNamedOnARow() async throws {
    let rig = try await ready()
    defer { rig.stop() }
    let carrier = try rig.project("carrier", on: "Mac Studio")
    let billing = try rig.project("billing", on: "Work Mac")
    #expect(rig.picker.mainHost == carrier.host)
    #expect(rig.picker.serverName(of: carrier) == nil && rig.picker.serverName(of: billing) == "Work Mac")
    // narrowed to the server that has no scratch sessions, there is no Scratch to offer; a server that is gone narrows nothing
    #expect(rig.picker.scratchTarget == carrier.host)
    rig.picker.server = billing.host
    #expect(rig.picker.narrowed == billing.host && rig.picker.scratchTarget == nil)
    #expect(pickerList(rig.picker.sections, server: rig.picker.narrowed).allSatisfy { $0.host == billing.host })
    rig.picker.server = "gone"
    #expect(rig.picker.narrowed == nil && rig.picker.scratchTarget == carrier.host)
}

@MainActor @Test func pickingAgainMovesTheScreenToTheOtherProjectWithWhatWasWritten() async throws {
    let rig = try await ready()
    defer { rig.stop() }
    let carrier = try rig.project("carrier", on: "Mac Studio")
    let billing = try rig.project("billing", on: "Work Mac")
    let chat = NewChat(picker: rig.picker, start: .chosen(.project(carrier)))
    // a picked project is there at once
    #expect(chat.draft != nil && chat.name() == "carrier" && chat.needsProject == false && chat.sent == nil)
    await load(chat)
    let draft = try #require(chat.draft)
    #expect(draft.folder == "/Users/dev/carrier" && chat.place(server: "Mac Studio") == "Mac Studio · carrier · main")
    await draft.useWorktree(true)
    #expect(chat.place(server: nil) == "carrier · origin/main")
    draft.text = "Check why the feed jumps"
    // the same project again keeps what was chosen
    chat.choose(.project(carrier))
    #expect(draft.worktree)
    // another server: nothing of the old workspace can be sent while the new one is read
    chat.choose(.project(billing))
    #expect(chat.draft === draft && draft.hostId == billing.host && draft.folder == nil && draft.canSendBox == false)
    await load(chat)
    #expect(draft.folder == billing.row.path && draft.text == "Check why the feed jumps" && chat.name() == "billing")
    // Scratch, on the server that has it, and back to a project
    chat.choose(.scratch(host: carrier.host))
    #expect(chat.scratch && chat.project == nil && chat.name() == "Scratch")
    await load(chat)
    #expect(draft.inScratch && draft.hostId == carrier.host && draft.text == "Check why the feed jumps")
    // a server with no scratch sessions leaves it where it is
    chat.choose(.scratch(host: billing.host))
    #expect(chat.scratch && draft.hostId == carrier.host && draft.inScratch)
    chat.choose(.project(carrier))
    await load(chat)
    #expect(chat.scratch == false && draft.inScratch == false && draft.folder == "/Users/dev/carrier" && draft.text == "Check why the feed jumps")
}

@MainActor @Test func theScreenKnowsItsServerBeforeThereIsADraft() async throws {
    let rig = try await ready()
    defer { rig.stop() }
    let billing = try rig.project("billing", on: "Work Mac")
    let chat = NewChat(picker: rig.picker, start: .folder(host: billing.host, path: billing.row.path, branch: nil))
    #expect(chat.draft == nil && chat.hostId == billing.host)
    await chat.prepare()
    #expect(chat.draft?.hostId == billing.host && chat.hostId == billing.host)
}

@MainActor @Test func theFirstMessageTurnsTheScreenIntoTheSessionAndARefusalKeepsIt() async throws {
    let rig = try await ready()
    defer { rig.stop() }
    let billing = try rig.project("billing", on: "Work Mac")
    let chat = NewChat(picker: rig.picker, start: .chosen(.project(billing)))
    await load(chat)
    chat.draft?.text = "Fix the invoice rounding"
    await chat.send()
    #expect(chat.sent == nil && chat.draft?.text == "Fix the invoice rounding" && chat.draft?.refusal != nil)
    let carrier = try rig.project("carrier", on: "Mac Studio")
    chat.choose(.project(carrier))
    await load(chat)
    await chat.send()
    let key = try #require(chat.sent)
    #expect(key.host == carrier.host && chat.firstMessage == "Fix the invoice rounding" && chat.draft?.text == "")
    let connection = try #require(rig.hosts.connection(for: carrier.host))
    #expect(await until { connection.sessions?.active.contains { $0.id == key.id } == true })
    // the chat says the message and what it went with before the server has answered
    let conversation = ConversationModel(hosts: { rig.hosts.client(for: $0) }, key: key, log: { _ in })
    chat.seed(conversation)
    #expect(conversation.loaded == false && conversation.firstMessage == "Fix the invoice rounding")
    #expect(conversation.agent == "claude" && conversation.agentChip(bundle: english.bundle, locale: english.locale) == ["Opus 5.5", "High", "Free"])
    // once sent it is that session's screen: nothing moves it, and a second send makes nothing
    chat.choose(.project(billing))
    await chat.send()
    #expect(chat.draft?.hostId == carrier.host && chat.sent == key)
}

@MainActor @Test func leavingKeepsTheUnsentMessageOnItsServerOnceAndSendingTakesItAway() async throws {
    let rig = try await ready()
    defer { rig.stop() }
    let carrier = try rig.project("carrier", on: "Mac Studio")
    let chat = NewChat(picker: rig.picker, start: .chosen(.project(carrier)))
    await load(chat)
    // nothing written keeps nothing
    await chat.save()
    chat.draft?.text = "Rename the flag"
    // leaving twice at once (the branch screen over it, then back to the list) keeps one draft
    async let first = chat.save()
    async let second = chat.save()
    _ = await (first, second)
    #expect(await until { unsent(rig, on: carrier.host).map(\.text) == ["Rename the flag"] })
    let row = NewSessionDraftRow(host: carrier.host, record: try #require(unsent(rig, on: carrier.host).first))

    let resumed = NewChat(picker: rig.picker, start: .draft(row))
    #expect(resumed.draft == nil)
    await resumed.prepare()
    #expect(resumed.draft?.text == "Rename the flag" && resumed.draft?.folder == "/Users/dev/carrier" && resumed.project?.row.name == "carrier" && resumed.needsProject == false)
    await load(resumed)
    await resumed.send()
    #expect(resumed.sent != nil)
    #expect(await until { unsent(rig, on: carrier.host).isEmpty })
}

@MainActor @Test func aFolderOpensItsProjectWithAWorktreeFromTheBranchAndOneThatIsNotListedAsksForAProject() async throws {
    let rig = try await ready()
    defer { rig.stop() }
    let carrier = try rig.project("carrier", on: "Mac Studio")
    let branch = NewChat(picker: rig.picker, start: .folder(host: carrier.host, path: carrier.row.path, branch: "main"))
    await branch.prepare()
    await load(branch)
    #expect(branch.draft?.worktree == true && branch.draft?.startBranch == "main" && branch.name() == "carrier")
    let gone = NewChat(picker: rig.picker, start: .folder(host: carrier.host, path: "/Users/dev/nowhere", branch: nil), pause: .milliseconds(1))
    await gone.prepare()
    #expect(gone.needsProject && gone.draft == nil)
    gone.choose(.project(carrier))
    #expect(gone.needsProject == false && gone.name() == "carrier")
}

@MainActor @Test func aCancelledPlanComesBackToItsProjectAsItWasSentAndALaterReadDoesNotUndoItsBranch() async throws {
    let rig = try await ready()
    defer { rig.stop() }
    let carrier = try rig.project("carrier", on: "Mac Studio")
    let plan = SessionPlan(agent: "claude", workspace: .folder(carrier.row.path), worktree: WorktreeRequest(from: "main", name: "keen-ghost-char", startFrom: .local), options: ["model": "sonnet"], text: "Try the cache")
    let chat = NewChat(picker: rig.picker, start: .plan(host: carrier.host, plan))
    await chat.prepare()
    await load(chat)
    let draft = try #require(chat.draft)
    #expect(draft.text == "Try the cache" && draft.worktree && draft.worktreeName == "keen-ghost-char" && draft.chosenOptions["model"] == "sonnet")
    // the screen reads again when it comes back from the branch screen: what was chosen stays
    await draft.load()
    #expect(draft.worktree && draft.worktreeName == "keen-ghost-char")
}

@MainActor @Test func aCancelledPlanIsKeptOnItsServerAtOnceWithItsFilesAndItsWorkspaceWhateverItIs() async throws {
    let rig = try await ready()
    defer { rig.stop() }
    let carrier = try rig.project("carrier", on: "Mac Studio")
    let id = "3f2b6a52-8f5e-4a63-9d5b-0a1d2c3e4f50"
    let copy = "/Users/dev/.carrier/sessions/pending/\(id)/shot.jpg"
    // a repository to clone: no project to open, and nothing to ask; its file comes back as a file and not as a line of text
    let cloned = NewChat(picker: rig.picker, start: .plan(host: carrier.host, SessionPlan(agent: "claude", workspace: .repo("acme/web"), text: "Fix the header\n\nAttached files:\n- \(copy)")))
    await cloned.prepare()
    #expect(cloned.needsProject == false && cloned.name() == "web")
    #expect(cloned.draft?.text == "Fix the header" && cloned.draft?.files.map(\.path) == [copy] && cloned.draft?.files.first?.copy?.id == id)
    #expect(await until { unsent(rig, on: carrier.host).first?.files.map(\.id) == [id] })
    #expect(unsent(rig, on: carrier.host).first.map { $0.plan.repo == "acme/web" && $0.text == "Fix the header" } == true)
    // Scratch comes back as Scratch
    let scratch = NewChat(picker: rig.picker, start: .plan(host: carrier.host, SessionPlan(agent: "claude", workspace: .scratch, text: "Just ask")))
    await scratch.prepare()
    #expect(scratch.scratch && scratch.needsProject == false && scratch.name() == "Scratch")
    #expect(await until { unsent(rig, on: carrier.host).contains { $0.plan.workspaceKind == .scratch && $0.text == "Just ask" } })
    await load(scratch)
    #expect(scratch.draft?.inScratch == true)
}

@MainActor @Test func aResumedDraftKeepsItsModelAndEffortWhenItsScreenReadsTheAgent() async throws {
    let rig = try await ready()
    defer { rig.stop() }
    let carrier = try rig.project("carrier", on: "Mac Studio")
    let plan = NewSessionDraftPlanRecord(workspaceKind: .folder, folder: carrier.row.path, worktree: false, agent: "claude", options: ["model": "sonnet", "effort": "low"])
    let client = try #require(rig.hosts.connection(for: carrier.host)?.client)
    let record = try #require(try await client.saveNewDraft(id: nil, text: "Think less", files: [], references: [], plan: plan, updatedAt: nil))
    let chat = NewChat(picker: rig.picker, start: .draft(NewSessionDraftRow(host: carrier.host, record: record)))
    await chat.prepare()
    #expect(chat.draft?.draftPlan().options == ["model": "sonnet", "effort": "low"])
    await chat.load()
    #expect(chat.draft?.chosenOptions == ["model": "sonnet", "effort": "low"])
    await chat.save()
    #expect(await until { unsent(rig, on: carrier.host).first?.plan.options == ["model": "sonnet", "effort": "low"] })
}

@MainActor @Test func leavingBeforeTheFolderIsReadKeepsTheProjectInTheDraft() async throws {
    let rig = try await ready()
    defer { rig.stop() }
    let carrier = try rig.project("carrier", on: "Mac Studio")
    let chat = NewChat(picker: rig.picker, start: .chosen(.project(carrier)))
    chat.draft?.text = "Quick note"
    await chat.save()
    #expect(await until { unsent(rig, on: carrier.host).first?.plan.folder == carrier.row.path })
    #expect(unsent(rig, on: carrier.host).first?.plan.workspaceKind == .folder)
    // nothing was said of a worktree yet: resuming it, the project says
    #expect(unsent(rig, on: carrier.host).first?.plan.worktree == nil)
}

@MainActor @Test func aLoadTheNextPickCancelledLeavesThatPicksFolderToItsOwnLoad() async throws {
    let rig = try await ready()
    defer { rig.stop() }
    let carrier = try rig.project("carrier", on: "Mac Studio")
    let web = try rig.project("web", on: "Mac Studio")
    let chat = NewChat(picker: rig.picker, start: .chosen(.project(carrier)))
    let draft = try #require(chat.draft)
    // the screen's task: cancelled by the next pick while it still waits for the host
    let first = Task { await draft.load() }
    await Task.yield()
    chat.choose(.project(web))
    first.cancel()
    await first.value
    await load(chat)
    #expect(draft.folder == web.row.path && draft.workspace != nil && draft.workspaceProblem == nil)
}

@MainActor @Test func changingProjectBeforeACancelledPlanHasLoadedKeepsThePickAndTheMessage() async throws {
    let rig = try await ready()
    defer { rig.stop() }
    let carrier = try rig.project("carrier", on: "Mac Studio")
    let web = try rig.project("web", on: "Mac Studio")
    let chat = NewChat(picker: rig.picker, start: .plan(host: carrier.host, SessionPlan(agent: "claude", folder: carrier.row.path, text: "Try the cache")))
    await chat.prepare()
    chat.choose(.project(web))
    await load(chat)
    let draft = try #require(chat.draft)
    #expect(draft.folder == web.row.path && chat.name() == "web" && draft.text == "Try the cache")
}

@MainActor @Test func aDraftWithAFileOnlyItsServerHasDoesNotMoveToAnotherServer() async throws {
    let rig = try await ready()
    defer { rig.stop() }
    let carrier = try rig.project("carrier", on: "Mac Studio")
    let billing = try rig.project("billing", on: "Work Mac")
    let file = DraftAttachmentRecord(id: "3f2b6a52-8f5e-4a63-9d5b-0a1d2c3e4f50", name: "shot.jpg", path: "/Users/dev/.carrier/sessions/pending/3f2b6a52-8f5e-4a63-9d5b-0a1d2c3e4f50/shot.jpg", size: 12)
    let plan = NewSessionDraftPlanRecord(workspaceKind: .folder, folder: carrier.row.path)
    let client = try #require(rig.hosts.connection(for: carrier.host)?.client)
    let record = try #require(try await client.saveNewDraft(id: nil, text: "What is wrong here", files: [file], references: [], plan: plan, updatedAt: nil))
    let chat = NewChat(picker: rig.picker, start: .draft(NewSessionDraftRow(host: carrier.host, record: record)))
    await chat.prepare()
    await load(chat)
    let draft = try #require(chat.draft)
    chat.choose(.project(billing))
    #expect(draft.hostId == carrier.host && draft.files.map(\.path) == [file.path] && chat.name() == "carrier")
    #expect(draft.refusal != nil)
    // without the file it goes where it is sent
    draft.files = []
    chat.choose(.project(billing))
    #expect(draft.hostId == billing.host && draft.refusal == nil && draft.text == "What is wrong here")
}

@MainActor @Test func aProjectOnTwoServersIsOneRowAndItsPlacesAreWhereTheChatCanMove() async throws {
    let rig = try await ready()
    defer { rig.stop() }
    let studio = try rig.project("web", on: "Mac Studio"), work = try rig.project("web", on: "Work Mac")
    let row = try #require(rig.picker.groups.first { $0.latest.row.name == "web" })
    // the fixture's sessions worked in it last on Work Mac
    #expect(row.places.map(\.hostName) == ["Work Mac", "Mac Studio"] && rig.picker.groups.filter { $0.latest.row.name == "web" }.count == 1)
    #expect(rig.picker.places(of: studio).map(\.id) == [work.id, studio.id])
    // the search keeps the whole row, and narrowing to a server leaves its own folder
    rig.picker.query = "web"
    #expect(rig.picker.groups.map { $0.places.count } == [2])
    rig.picker.query = ""
    rig.picker.server = studio.host
    #expect(rig.picker.groups.first { $0.latest.row.name == "web" }?.places.map(\.host) == [studio.host])
    #expect(rig.picker.folderHosts.map(\.name) == ["Mac Studio"])
    rig.picker.server = nil
    #expect(rig.picker.folderHosts.map(\.name) == ["Mac Studio", "Work Mac"])
    // a picker of one server still knows where else the project is
    let only = NewSessionPicker(connections: rig.hosts, log: { _ in }, bundle: english.bundle, locale: english.locale, only: studio.host, sharing: rig.picker)
    #expect(only.places(of: studio).map(\.host) == [work.host, studio.host] && only.folderHosts.map(\.id) == [studio.host])
    let chat = NewChat(picker: only, start: .chosen(.project(studio)))
    await load(chat)
    let other = try #require(only.places(of: studio).first { $0.host != studio.host })
    chat.choose(.project(other))
    await load(chat)
    #expect(chat.draft?.hostId == work.host && chat.draft?.folder == work.row.path && chat.project?.id == work.id)
}

@MainActor @Test func theMachinesOfACardAreTheOnesItsDraftCouldMoveToAndNoneWhenThereIsNoChoice() async throws {
    let rig = try await ready()
    defer { rig.stop() }
    let studio = try rig.project("web", on: "Mac Studio")
    let chat = NewChat(picker: rig.picker, start: .chosen(.project(studio)))
    await load(chat)
    #expect(chat.machines.map(\.name) == ["Work Mac", "Mac Studio"] && chat.machines.map(\.path) == ["~/web", "~/web"])
    chat.draft?.text = "Keep these words"
    chat.choose(try #require(chat.machines.first { $0.name == "Work Mac" }).choice)
    await load(chat)
    #expect(chat.draft?.draftHost.name == "Work Mac" && chat.draft?.text == "Keep these words")
    // a project of one server, and a scratch session while only one server has them, have nothing to choose
    chat.choose(.project(try rig.project("carrier", on: "Mac Studio")))
    #expect(chat.machines.isEmpty)
    chat.choose(.scratch(host: studio.host))
    #expect(chat.scratch && chat.machines.isEmpty)
}

@MainActor @Test func aFolderChosenInTheBrowserStartsItsSessionThereWithItsNameAndAListedOneIsItsProject() async throws {
    let rig = try await ready()
    defer { rig.stop() }
    let carrier = try rig.project("carrier", on: "Mac Studio")
    #expect(rig.picker.folderChoice("/Users/dev/carrier", on: carrier.host) == .project(carrier))
    let choice = try #require(rig.picker.folderChoice("/Users/dev/code/dotfiles", on: carrier.host))
    let chat = NewChat(picker: rig.picker, start: .chosen(choice))
    await load(chat)
    let draft = try #require(chat.draft)
    #expect(chat.name() == "dotfiles" && chat.project?.row.tile != nil && draft.folder == "/Users/dev/code/dotfiles" && draft.workspace?.git == true)
    draft.text = "Tidy the aliases"
    await chat.send()
    #expect(chat.sent != nil)
}

@MainActor @Test func aNewProjectIsOnlyThePlanUntilTheFirstMessageAndTheDraftMovesToItWithWhatWasWritten() async throws {
    let rig = try await ready()
    defer { rig.stop() }
    let carrier = try rig.project("carrier", on: "Mac Studio")
    let billing = try rig.project("billing", on: "Work Mac")
    let chat = NewChat(picker: rig.picker, start: .chosen(.newProject(host: carrier.host, name: "starfish")))
    let draft = try #require(chat.draft)
    // planned at once, with the projects folder the server's list said
    #expect(draft.folder == "/Users/dev/projects/local/starfish" && draft.newProject == "starfish" && chat.name() == "starfish")
    await load(chat)
    #expect(draft.folder == "/Users/dev/projects/local/starfish" && draft.projectNote != nil && draft.offersWorktree == false)
    draft.text = "Start a parser"
    // from a project to a new one on another server, and the read of the old one changes nothing
    chat.choose(.project(billing))
    let before = draft.starts
    chat.choose(.newProject(host: billing.host, name: "urchin"))
    #expect(draft.starts > before && draft.newProject == "urchin" && draft.hostId == billing.host && draft.text == "Start a parser")
    await load(chat)
    #expect(draft.folder == "/Users/dev/projects/local/urchin" && draft.newProject == "urchin")
    await chat.send()
    let key = try #require(chat.sent)
    let connection = try #require(rig.hosts.connection(for: billing.host))
    #expect(await until { connection.sessions?.active.first { $0.id == key.id }?.folder == "/Users/dev/projects/local/urchin" })
}
