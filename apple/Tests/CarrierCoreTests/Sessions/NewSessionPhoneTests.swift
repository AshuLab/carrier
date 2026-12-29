import Foundation
import Testing

@testable import CarrierCore

// The phone's new session end to end, on the fixture servers of the iPhone app (`ios/Carrier/Fixtures/hosts.json`) read through the same connections the app holds: the project picker across servers, the draft of a project on its own
// server, what sending makes, and that the new session reaches the list by the server's change notice.

private let phoneFixtures = testPaths().root.appendingPathComponent("ios/Carrier/Fixtures").path

private func until(_ done: @escaping @MainActor () -> Bool) async -> Bool {
    for _ in 0..<6000 {
        if await done() { return true }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return false
}

private final class Readers: @unchecked Sendable {
    private let lock = NSLock()
    private var links: [ServiceAddress: SessionsLink] = [:]
    func link(for address: ServiceAddress) -> SessionsLink {
        lock.withLock {
            if let known = links[address] { return known }
            let made = SessionsLink(address: address, pace: { 0.02 }, looking: { true }, safety: { _ in 20 }, log: { _ in })
            links[address] = made
            return made
        }
    }
}

@MainActor final class PhoneRig {
    let fixtureHosts: FixtureHosts
    let hosts: HostConnections
    let picker: NewSessionPicker
    private let scratch = NSTemporaryDirectory() + "carrier-new-session-phone-\(UUID().uuidString)"

    init() throws {
        let registry = ServerRegistry(file: StateFile(fileURL: URL(fileURLWithPath: scratch + "/servers.json"), label: "servers"), tokens: MemoryTokenStore(), thisMac: false)
        fixtureHosts = try FixtureHosts(plan: FixtureHosts.Plan(fixtures: phoneFixtures), registry: registry, down: false, reading: false)
        let readers = Readers()
        hosts = HostConnections(registry: registry, links: { readers.link(for: $0) })
        picker = NewSessionPicker(connections: hosts, log: { _ in }, bundle: english.bundle, locale: english.locale)
        hosts.start()
    }

    func stop() {
        hosts.stop()
        fixtureHosts.stop()
        try? FileManager.default.removeItem(atPath: scratch)
    }

    func project(_ name: String, on server: String) throws -> PickerProject {
        try #require(picker.sections.first { $0.name == server }?.projects.first { $0.row.name == name })
    }
}

@MainActor @Test func theProjectsOfEveryServerThatAnswersAreListedByServerAndThoseThatDoNotAreNotPickable() async throws {
    let rig = try PhoneRig()
    defer { rig.stop() }
    #expect(await until { rig.hosts.shown.filter { $0.reach.answers }.count == 2 })
    await rig.picker.refresh()
    let sections = rig.picker.sections
    #expect(sections.map(\.name) == ["Mac Studio", "Work Mac", "build-box", "Home server"])
    #expect(sections[0].projects.map(\.row.name).sorted() == ["api-core", "carrier", "scheduler", "storefront", "web"])
    #expect(sections[1].projects.map(\.row.name).sorted() == ["billing", "customer-onboarding-and-billing-portal-frontend", "docs", "web"])
    // the one that does not answer and the one that asks for a token are listed by their state, with nothing to pick
    #expect(sections[2...].allSatisfy { $0.answers == false && $0.projects.isEmpty })
    // the search goes across servers; the sessions of the fixture say which project a session worked in last
    rig.picker.query = "web"
    #expect(rig.picker.sections.flatMap(\.projects).map(\.hostName).sorted() == ["Mac Studio", "Work Mac"])
    rig.picker.query = ""
    #expect(recentProjects(rig.picker.sections).isEmpty == false)
    // from a host's page, that host alone
    let studio = try #require(sections.first)
    let only = NewSessionPicker(connections: rig.hosts, log: { _ in }, bundle: english.bundle, locale: english.locale, only: studio.id)
    #expect(only.sections.map(\.id) == [studio.id])
}

@MainActor @Test func aDraftStartsOnTheServerOfItsProjectWithTheBranchAndTheAgentTheMacDecidesAndSendingMakesTheSessionThereAndTheListSeesIt() async throws {
    let rig = try PhoneRig()
    defer { rig.stop() }
    #expect(await until { rig.hosts.shown.filter { $0.reach.answers }.count == 2 })
    await rig.picker.refresh()
    let carrier = try rig.project("carrier", on: "Mac Studio")
    let draft = try #require(rig.picker.draft(for: carrier))
    await draft.load()
    await draft.loadOptions()
    #expect(draft.hostId == carrier.host && draft.folder == "/Users/dev/carrier" && draft.agent == "claude")
    // the folder is a repository on main with uncommitted files: the base folder, the card says its branch, and the agent chip its model and reasoning
    #expect(draft.worktree == false && draft.workplace == Workplace(worktree: false, newBranch: nil, from: "main") && draft.warning != nil && draft.leftBehindNote == nil)
    #expect(draft.agentChip == ["Opus 5.5", "High", "Free"])
    // a worktree from the branch asked for, and a model with its own reasoning levels
    await draft.useWorktree(true)
    #expect(draft.workplace == Workplace(worktree: true, newBranch: "carrier/" + draft.worktreeName, from: "origin/main") && draft.worktreeName.isEmpty == false)
    // the folder's uncommitted files are not in a new worktree, which the card's warnings say
    #expect(draft.warning == nil && draft.leftBehindNote == "3 uncommitted files stay in your folder, not in the worktree.")
    draft.choose(option: "model", value: "haiku")
    #expect(draft.agentChip == ["Haiku 5.5", "Free"])
    // nothing exists on the server until the message is sent
    let connection = try #require(rig.hosts.connection(for: carrier.host))
    let before = connection.sessions?.active.count ?? 0
    #expect(draft.canSend == false)
    draft.text = "Check why the feed jumps"
    #expect(draft.canSend)
    let id = try #require(await draft.send())
    // the server tells the change and the list holds the session, working, in a worktree of the project
    #expect(await until { connection.sessions?.active.contains { $0.id == id } == true })
    #expect((connection.sessions?.active.count ?? 0) == before + 1)
    let made = try #require(connection.sessions?.active.first { $0.id == id })
    #expect(made.agent == "claude" && made.folder.contains("worktrees/carrier/"))
    #expect(draft.text == "" && draft.refusal == nil)
}

@MainActor @Test func aServerThatRefusesTheSessionIsSaidInItsWordsAndTheDraftKeepsTheMessage() async throws {
    let rig = try PhoneRig()
    defer { rig.stop() }
    #expect(await until { rig.hosts.shown.filter { $0.reach.answers }.count == 2 })
    await rig.picker.refresh()
    let billing = try rig.project("billing", on: "Work Mac")
    let draft = try #require(rig.picker.draft(for: billing))
    await draft.load()
    await draft.loadOptions()
    draft.text = "Fix the invoice rounding"
    #expect(await draft.send() == nil)
    #expect(draft.refusal?.shown(bundle: english.bundle, locale: english.locale).contains("cannot be read") == true)
    #expect(draft.text == "Fix the invoice rounding" && draft.sending == false)
}

@MainActor @Test func aMessageKeptByThePickerStartsTheNextDraftOnceAndWhateverTheyLeftEmptyKeepsNothing() async throws {
    let rig = try PhoneRig()
    defer { rig.stop() }
    #expect(await until { rig.hosts.shown.filter { $0.reach.answers }.count == 2 })
    await rig.picker.refresh()
    let carrier = try rig.project("carrier", on: "Mac Studio")
    let billing = try rig.project("billing", on: "Work Mac")
    // the person went back from the write screen, or a cancelled preparation lost its project: the words go to the project picked next, on whichever server
    rig.picker.keep("Check why the feed jumps")
    let first = try #require(rig.picker.draft(for: billing))
    await first.load()
    #expect(first.text == "Check why the feed jumps")
    // handed over once: another draft starts clean
    let second = try #require(rig.picker.draft(for: carrier))
    await second.load()
    #expect(second.text == "")
    // a message erased down to nothing is nothing to keep
    rig.picker.keep("first")
    rig.picker.keep("  \n")
    let third = try #require(rig.picker.draft(for: carrier))
    await third.load()
    #expect(third.text == "")
}

@MainActor @Test func aScratchDraftHasNoProjectAndStartsOnTheServerOfTheLatestProjectWhenItHasScratchSessionsElseOnOneThatDoes() async throws {
    let rig = try PhoneRig()
    defer { rig.stop() }
    #expect(await until { rig.hosts.shown.filter { $0.reach.answers }.count == 2 })
    #expect(await until { rig.hosts.shown.filter { $0.reach.answers }.allSatisfy { $0.offers != nil } })
    await rig.picker.refresh()
    let studio = try rig.project("carrier", on: "Mac Studio").host
    let work = try rig.project("billing", on: "Work Mac").host
    // only Mac Studio says it has scratch sessions: the latest project's server when it does, else the one that does, and none for a server that answers without them
    #expect(rig.picker.scratchHost(preferring: studio) == studio)
    #expect(rig.picker.scratchHost(preferring: work) == studio)
    #expect(rig.picker.scratchHost(preferring: nil) == studio)
    #expect(rig.picker.scratchDraft(on: work) == nil)
    let draft = try #require(rig.picker.scratchDraft(on: studio))
    await draft.load()
    #expect(draft.hostId == studio && draft.inScratch && draft.folder == nil && draft.hasWorkspace && draft.workplace == nil)
}

@MainActor @Test func aPickerThatSharesAnotherOpensWithItsProjectsAlreadyRead() async throws {
    let rig = try PhoneRig()
    defer { rig.stop() }
    #expect(await until { rig.hosts.shown.filter { $0.reach.answers }.count == 2 })
    await rig.picker.refresh()
    let sheet = NewSessionPicker(connections: rig.hosts, log: { _ in }, bundle: english.bundle, locale: english.locale, sharing: rig.picker)
    #expect(sheet.sections == rig.picker.sections && sheet.sections.allSatisfy { $0.loading == false })
    let carrier = try rig.project("carrier", on: "Mac Studio")
    let model = try #require(sheet.projectsModel(for: carrier.host))
    #expect(model === rig.picker.projectsModel(for: carrier.host))
    #expect(model.isListening)
}

@MainActor @Test func aProjectsPageIsReadFromTheModelThePickerHoldsAndCheckAgainMeasuresIt() async throws {
    let rig = try PhoneRig()
    defer { rig.stop() }
    #expect(await until { rig.hosts.shown.filter { $0.reach.answers }.count == 2 })
    await rig.picker.refresh()
    let carrier = try rig.project("carrier", on: "Mac Studio")
    let model = try #require(rig.picker.projectsModel(for: carrier.host))
    #expect(model === rig.picker.projectsModel(for: carrier.host))
    await model.refreshDisk(.read, of: [carrier.row.path])
    let figure = try #require(model.disk[hostFolder(carrier.row.path, home: model.home)])
    #expect(figure.bytes.map { $0 > 20_000_000_000 } == true)
    let refs = model.refs(of: carrier.row.path)
    refs.enter()
    await refs.load(nil)
    let parts = refs.diskParts(bundle: english.bundle, locale: english.locale)
    #expect(parts.map(\.id) == ["main", "sessions", "epics", "other"])
    #expect(parts[1].words?.contains("10 worktrees") == true && parts[1].words?.contains("unsaved work") == true && parts[2].words == "Nothing")
    #expect(refs.total() == figure.bytes)
    // Check again measures anew: the figure's time moves to now
    let before = try #require(figure.measuredAt)
    await refs.checkAgain(nil)
    let after = try #require(model.disk[hostFolder(carrier.row.path, home: model.home)]?.measuredAt)
    #expect(after > before && refs.checkFailed == false)
}

// a draft says its server by name ("Mac Studio is not answering"), from the start and not only once it has moved
@MainActor @Test func aDraftNamesItsServerTheWayThePersonKnowsIt() async throws {
    let rig = try PhoneRig()
    defer { rig.stop() }
    #expect(await until { rig.hosts.shown.filter { $0.reach.answers }.count == 2 })
    await rig.picker.refresh()
    let draft = try #require(rig.picker.draft(for: try rig.project("carrier", on: "Mac Studio")))
    #expect(draft.draftHost.name == "Mac Studio")
    let other = try #require(rig.picker.draft(for: try rig.project("billing", on: "Work Mac")))
    #expect(other.draftHost.name == "Work Mac")
}
