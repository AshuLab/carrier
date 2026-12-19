import Foundation
import Testing

@testable import CarrierCore

// The approvals answered from the phone, on the fixture servers of the iPhone app (`ios/Carrier/Fixtures/hosts.json`) read through the same connections the app holds: `ConversationModel.answer` is the Mac's own, and the fixture host answers `answer` in memory,
// so a permission, an `AskUserQuestion` and a plan are answered and the session goes on, and the approval of a run (a session another one started) is not the person's to answer.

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

@MainActor private final class Rig {
    let fixtureHosts: FixtureHosts
    let hosts: HostConnections
    private let scratch = NSTemporaryDirectory() + "carrier-approval-answers-\(UUID().uuidString)"

    init() throws {
        let registry = ServerRegistry(file: StateFile(fileURL: URL(fileURLWithPath: scratch + "/servers.json"), label: "servers"), tokens: MemoryTokenStore(), thisMac: false)
        fixtureHosts = try FixtureHosts(plan: FixtureHosts.Plan(fixtures: phoneFixtures), registry: registry, down: false, reading: false)
        let readers = Readers()
        hosts = HostConnections(registry: registry, links: { readers.link(for: $0) })
        hosts.start()
    }

    func stop() {
        hosts.stop()
        fixtureHosts.stop()
        try? FileManager.default.removeItem(atPath: scratch)
    }

    /// The conversation of the session with that title on Mac Studio, read once.
    func conversation(_ title: String) async throws -> ConversationModel {
        #expect(await until { self.hosts.shown.filter { $0.reach.answers }.count == 2 })
        let all = AllSessions(connections: hosts)
        #expect(await until { all.active.contains { $0.title == title } })
        let row = try #require(all.active.first { $0.title == title })
        let model = ConversationModel(hosts: { [hosts] in hosts.client(for: $0) }, key: row.key, log: { _ in })
        await model.poll()
        return model
    }
}

@MainActor @Test func aPermissionIsAnsweredWithTheChoiceTheProviderListedAndTheSessionGoesOn() async throws {
    let rig = try Rig()
    defer { rig.stop() }
    let model = try await rig.conversation("Run the integration tests")
    let card = try #require(pendingApprovals(model.rows).first)
    #expect(card.tool == "Bash" && card.arg == "pnpm test:integration --filter auth" && card.questions.isEmpty)
    #expect(card.choices.map(\.label) == ["Yes", "Yes, and do not ask again for pnpm test", "No, and tell it what to do"] && card.choices.map(\.allow) == [true, true, false])
    #expect(model.takesMessages && model.busy)
    await model.answer(card.approvalId, choice: card.choices[0].id)
    #expect(pendingApprovals(model.rows).isEmpty)
    #expect(model.rows.contains { if case .decided(_, _, let allow) = $0 { allow } else { false } })
    // the turn ends by itself a moment later: the host went on with what it was asked
    var ended = false
    for _ in 0..<600 where ended == false {
        await model.poll()
        ended = model.busy == false
        if ended == false { try? await Task.sleep(for: .milliseconds(10)) }
    }
    #expect(ended)
    #expect(model.rows.contains { if case .agent(_, let text, _) = $0 { text.hasPrefix("Thanks") } else { false } })
}

@MainActor @Test func aChoiceThatDoesNotAllowIsAnsweredToo() async throws {
    let rig = try Rig()
    defer { rig.stop() }
    let model = try await rig.conversation("Plan the FoldCard migration")
    let card = try #require(pendingApprovals(model.rows).first)
    // a plan is the generic card with its text as the argument
    #expect(card.tool == "ExitPlanMode" && card.arg?.hasPrefix("Unify into FoldCard") == true && card.choices.map(\.label).last == "Keep planning")
    await model.answer(card.approvalId, choice: card.choices[2].id)
    #expect(pendingApprovals(model.rows).isEmpty)
    #expect(model.rows.contains { if case .decided(_, _, let allow) = $0 { allow == false } else { false } })
}

@MainActor @Test func aQuestionTakesOneAnswerPerQuestionAndTheHostKeepsThemByTheTextOfTheQuestion() async throws {
    let rig = try Rig()
    defer { rig.stop() }
    let model = try await rig.conversation("Decide the chevron of the cards")
    let card = try #require(pendingApprovals(model.rows).first)
    #expect(card.questions.map(\.multiSelect) == [false, true] && card.questions.map(\.header) == ["Chevron", "Order"])
    await model.answer(card.approvalId, choice: "allow", answers: ["Which chevron stays for all the cards?": "CardChevron", "Which cards move first?": "The tools group, Setup"])
    #expect(pendingApprovals(model.rows).isEmpty)
    let decided = model.rows.compactMap { row -> String? in if case .decided(_, let text, _) = row { text } else { nil } }
    #expect(decided.count == 1 && decided[0].contains("CardChevron") && decided[0].contains("The tools group, Setup"))
}

@MainActor @Test func anApprovalThatIsNotWaitingOrAChoiceThatIsNotItsIsRefusedInWordsAndTheCardStays() async throws {
    let rig = try Rig()
    defer { rig.stop() }
    let model = try await rig.conversation("Run the integration tests")
    let card = try #require(pendingApprovals(model.rows).first)
    await model.answer(card.approvalId, choice: "not-a-choice")
    #expect(model.refusal != nil && pendingApprovals(model.rows).count == 1)
    await model.answer("not-waiting", choice: card.choices[0].id)
    #expect(model.refusal != nil && pendingApprovals(model.rows).count == 1)
}

@MainActor @Test func theApprovalOfARunIsShownAndTheSessionTakesNothingFromThePerson() async throws {
    let rig = try Rig()
    defer { rig.stop() }
    let model = try await rig.conversation("Check the auth migration (a run)")
    #expect(model.parentId == "c3000000-0000-4000-8000-000000000006" && model.takesMessages == false)
    #expect(pendingApprovals(model.rows).count == 1)
}
