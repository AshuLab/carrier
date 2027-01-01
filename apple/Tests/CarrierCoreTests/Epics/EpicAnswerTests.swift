import Foundation
import Testing
@testable import CarrierCore

private func asking(
    _ kind: String = "agent_needs_human", status: PanelEpic.Status = .needsHuman, stage: PanelEpic.Stage = .ship, reason: String = "Which column?",
    options: [PanelEpic.Option]? = nil, finishedAt: Int = 500
) -> PanelEpic {
    var epic = PanelEpic(
        repo: "acme/web", issue: 12, status: status, stage: stage, round: nil, maxReviews: 5, blockers: 0, stageSince: 100,
        lastActivityAt: nil, issueUrl: "https://github.com/acme/web/issues/12", prUrl: nil, lastError: nil, needsHumanReason: reason,
        slices: nil, executionId: nil
    )
    epic.needsHumanKind = kind
    epic.needsHumanOptions = options
    epic.finishedAt = finishedAt
    return epic
}

private func piece(_ epic: PanelEpic, sessions: SessionsReply? = nil, canAnswer: Bool = true, running: Bool = true) -> AnswerPiece? {
    answerPiece(epic, sessions: sessions, canAnswer: canAnswer, running: running, bundle: english.bundle, locale: english.locale)
}

private func snapshot(_ epics: [PanelEpic], now: Int) throws -> PanelSnapshot {
    var object = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: testPaths().fixtures.appendingPathComponent("snapshot.json"))) as? [String: Any])
    object["epics"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(epics))
    (object["queue"], object["done"], object["finished"], object["now"]) = ([Any](), [Any](), [Any](), now)
    return try decodeSnapshot(JSONSerialization.data(withJSONObject: object))
}

/// A plain question, for the sends that only need one.
private var aPiece: AnswerPiece { piece(asking())! }

private let ref = EpicRef(repo: "acme/web", issue: 12)

/// Scratch preferences, removed after `body`.
@MainActor private func withStore(_ body: (@MainActor () -> EpicAnswers) throws -> Void) rethrows {
    let suite = "epic-answers-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    try body { EpicAnswers(defaults: defaults, carrierFolder: "/tmp/no-carrier", host: { _ in nil }) }
}

private func uploaded(_ path: String) -> AttachedFile {
    var file = AttachedFile(path: path, kind: .other, size: 3)
    file.copy = HostCopy(id: "c1", at: Date())
    return file
}

@Test func theBoxIsOnlyThereForAQuestionARunningEngineCanTake() {
    #expect(piece(asking()) != nil && piece(asking("triage_human")) != nil)
    for kind in ["review_limit", "lead_limit", "usage_limit", "timeout", "auth", "brand_new"] { #expect(piece(asking(kind)) == nil, "\(kind)") }
    #expect(piece(asking(status: .running)) == nil)
    #expect(piece(asking(), canAnswer: false) == nil)
    #expect(piece(asking(), running: false) == nil)
}

@Test func theQuestionIsTheTitleWithShortOptionsAndTheWordsUnderItOtherwise() throws {
    let options = [PanelEpic.Option(title: "A"), PanelEpic.Option(title: "B")]
    let short = try #require(piece(asking(options: options)))
    #expect((short.title, short.words, short.subtitle) == ("Which column?", nil, "The builder asks · choose one or write"))
    let plain = try #require(piece(asking(stage: .review)))
    #expect((plain.title, plain.words, plain.subtitle) == ("The reviewer needs your answer", "Which column?", "It stopped during the review"))
    let long = try #require(piece(asking(reason: String(repeating: "x", count: 121), options: options)))
    #expect(long.title == "The builder needs your answer" && long.words?.count == 121)
}

@Test func aTriageThatLeftItToAPersonShowsWhatItSaidAndNotTheWayToGitHub() throws {
    var epic = asking("triage_human", reason: "triage left a decision for a person: answer its comment on the issue")
    epic.preparing = "triage"
    let session = #"{"executionId":"e1","stage":"triage","role":"ship","agent":{"harness":"claude","model":"m"},"startedAt":1,"finishedAt":2,"status":"finished","result":{"outcome":"completed","summary":"A product decision is missing"}}"#
    let sessions = SessionsReply(sessions: [try JSONDecoder().decode(SessionsReply.Session.self, from: Data(session.utf8))])
    #expect(piece(epic, sessions: sessions)?.words == "A product decision is missing")
    #expect(piece(epic)?.words == "Triage left a decision for you.")
}

@MainActor @Test func theDraftStaysAcrossRunsAndANewStopStartsEmpty() {
    withStore { store in
        let first = store()
        let box = first.box(ref, stop: "500")
        box.text = "Keep it"
        box.option = "A"
        box.files = [uploaded("/h/sessions/pending/c1/a.png")]
        let back = store().box(ref, stop: "500")
        #expect((back.text, back.option, back.files.map(\.path), back.files.first?.copy?.id) == ("Keep it", "A", ["/h/sessions/pending/c1/a.png"], "c1"))
        #expect(store().box(ref, stop: "900").text == "")
    }
}

@MainActor @Test func optionsTextAndFilesAloneCanBeSentAndTheLimitsAreSaidBefore() {
    withStore { store in
        let box = store().box(ref, stop: "500")
        #expect(box.canSend == false)
        box.option = "A"
        #expect(box.canSend && box.answer(to: aPiece) == EpicAnswer(option: "A"))
        box.option = nil
        box.text = "  words \n"
        #expect(box.canSend && box.answer(to: aPiece) == EpicAnswer(text: "words"))
        box.text = ""
        box.files = [uploaded("/h/a.png")]
        #expect(box.canSend && box.answer(to: aPiece) == EpicAnswer(files: ["/h/a.png"]))
        box.text = String(repeating: "x", count: 8000)
        #expect(box.canSend)
        box.text += "x"
        #expect(box.canSend == false && box.blocked(bundle: english.bundle, locale: english.locale) == "1 character over what an answer takes (8,000).")
        box.text = ""
        box.files = (0...10).map { uploaded("/h/\($0).png") }
        #expect(box.canSend == false && box.blocked(bundle: english.bundle, locale: english.locale) == "An answer takes at most 10 files.")
        var gone = uploaded("/h/gone.png")
        gone.problem = .missing
        box.files = [gone]
        #expect(box.canSend == false && box.blocked() != nil)
    }
}

@MainActor @Test func aTakenAnswerShowsAtOnceAsYouAndOnceWhenTheReplyListsIt() throws {
    try withStore { store in
        let answers = store()
        let box = answers.box(ref, stop: "500")
        box.text = "Keep it"
        box.files = [uploaded("/h/a.png")]
        let question = try #require(piece(asking()))
        #expect(answers.begin(box, piece: aPiece, at: 10_000) != nil)
        #expect(answers.begin(box, piece: aPiece, at: 10_001) == nil, "one send at a time")
        answers.finished(ref, box, piece: question, result: .resumed)
        #expect(answers.answered(ref, stop: question.stop) && answers.answered(ref, stop: "900") == false)
        let mine = answers.answers(ref, reply: nil)
        #expect(mine.map(\.text) == ["Keep it"] && mine.first?.stage == "ship" && mine.first?.files == ["a.png"])
        var reply = try JSONDecoder().decode(EpicReply.self, from: Data(contentsOf: testPaths().fixtures.appendingPathComponent("reply-epic.json")))
        reply.answers = [EpicReply.Answer(at: 10_200, stage: "ship", text: "Keep it", files: ["a.png"])]
        #expect(answers.answers(ref, reply: reply) == reply.answers)
        #expect(store().box(ref, stop: "500").text == "", "the draft went")
    }
}

@MainActor @Test func aRefusalKeepsTheDraftAndSaysWhy() throws {
    try withStore { store in
        let answers = store()
        let box = answers.box(ref, stop: "500")
        box.text = "Keep it"
        let question = try #require(piece(asking()))
        _ = answers.begin(box, piece: aPiece, at: 10_000)
        let refusal = Refusal(code: "resume.answerFileTooLarge", text: "answer file too large")
        answers.finished(ref, box, piece: question, result: .refused(refusal), bundle: english.bundle, locale: english.locale)
        #expect(box.text == "Keep it" && box.phase == .idle && box.canSend)
        #expect(box.problem == "A file attached to the answer is larger than 25 MB, so nothing was changed.")
        #expect(answers.answered(ref, stop: question.stop) == false)
    }
}

@MainActor @Test func aLostReplyWaitsForTheEngineBeforeAnotherSend() throws {
    try withStore { store in
        let answers = store()
        let box = answers.box(ref, stop: "500")
        box.text = "Keep it"
        let question = try #require(piece(asking()))
        _ = answers.begin(box, piece: aPiece, at: 10_000)
        answers.finished(ref, box, piece: question, result: .unanswered)
        #expect(box.canSend == false && box.text == "Keep it")
        #expect(store().box(ref, stop: "500").canSend == false, "also after the app opens again")
        answers.settle(try snapshot([asking()], now: 20_000), replies: { _ in nil })
        #expect(box.canSend == false)
        answers.settle(try snapshot([asking()], now: 70_000), replies: { _ in nil }, bundle: english.bundle, locale: english.locale)
        #expect(box.canSend && box.problem?.hasPrefix("Fleet did not take your answer") == true)
    }
}

@MainActor @Test func aLostReplyThatTheEngineListsDropsTheDraft() throws {
    try withStore { store in
        let answers = store()
        let box = answers.box(ref, stop: "500")
        box.text = "Keep it"
        _ = answers.begin(box, piece: aPiece, at: 10_000)
        answers.finished(ref, box, piece: try #require(piece(asking())), result: .unanswered)
        var reply = try JSONDecoder().decode(EpicReply.self, from: Data(contentsOf: testPaths().fixtures.appendingPathComponent("reply-epic.json")))
        reply.answers = [EpicReply.Answer(at: 10_100, stage: "ship", text: "Keep it", files: [])]
        answers.settle(try snapshot([asking()], now: 20_000), replies: { _ in reply })
        #expect(store().box(ref, stop: "500").text == "")
        #expect(answers.answered(ref, stop: "500"), "the box goes, although the epic still waits")
        #expect(answers.answers(ref, reply: reply) == reply.answers && answers.answers(ref, reply: nil) == reply.answers)
    }
}

@MainActor @Test func aStopThatIsOverDropsItsDraftButNotOneBeingSent() throws {
    try withStore { store in
        let answers = store()
        let box = answers.box(ref, stop: "500")
        box.text = "Keep it"
        _ = answers.begin(box, piece: aPiece, at: 10_000)
        answers.settle(try snapshot([asking(status: .running)], now: 20_000), replies: { _ in nil })
        #expect(store().box(ref, stop: "500").text == "Keep it", "the engine moves the epic before it replies")
        let other = EpicRef(repo: "acme/web", issue: 13)
        var second = asking()
        second.issue = 13
        answers.box(other, stop: "500").text = "Old"
        second.status = .running
        answers.settle(try snapshot([second], now: 20_000), replies: { _ in nil })
        #expect(store().box(other, stop: "500").text == "")
    }
}

@MainActor @Test(arguments: ["resume.savedWhileStopping", "resume.savedNotRestarted"])
func anAnswerTheEngineSavedIsNotOfferedAgainAndSaysItDidNotRestart(code: String) throws {
    try withStore { store in
        let answers = store()
        let box = answers.box(ref, stop: "500")
        box.text = "Keep it"
        let question = try #require(piece(asking()))
        _ = answers.begin(box, piece: aPiece, at: 10_000)
        answers.finished(ref, box, piece: question, result: .refused(Refusal(code: code, text: "saved")), bundle: english.bundle, locale: english.locale)
        #expect(answers.answered(ref, stop: question.stop) && answers.answers(ref, reply: nil).map(\.text) == ["Keep it"])
        #expect(answers.note(ref, stop: question.stop)?.hasPrefix("Saved.") == true && answers.note(ref, stop: "900") == nil)
    }
}

@MainActor @Test func aFileThatDidNotGoUpStaysInTheDraft() async throws {
    let file = FileManager.default.temporaryDirectory.appendingPathComponent("answer-\(UUID().uuidString).txt")
    try Data("abc".utf8).write(to: file)
    defer { try? FileManager.default.removeItem(at: file) }
    let suite = "epic-answers-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    func store() -> EpicAnswers { EpicAnswers(defaults: defaults, carrierFolder: "/tmp/no-carrier", host: { _ in nil }) }
    let answers = store()
    let first = answers.box(ref, stop: "500")
    let gone = file.path + ".gone"
    first.files = [file.path, gone].map {
        var chip = AttachedFile(path: $0, kind: .other, size: 3, problem: .notUploaded)
        chip.source = $0
        return chip
    }
    let again = store()
    let back = again.box(ref, stop: "500")
    await back.uploads.settled()
    #expect(back.files.map(\.path) == [file.path, gone])
    // no host here: the one still there is tried again and says so, the other says it is gone
    #expect(back.files.last?.problem == .missing)
    #expect(back.files.first?.problem != nil && back.files.first?.problem != .missing && back.files.first?.source == file.path)
}

// MARK: a disagreement

private func disputed(
    _ kind: String = "review_limit", slot: String = "reviewer", name: String? = nil, blockers: [String] = ["Drop the column"], summary: String? = "Clients read it."
) -> PanelEpic {
    var epic = asking(kind, stage: .review)
    epic.round = 2
    epic.positions = .init(reviewer: .init(slot: slot, name: name, blockers: blockers), author: summary.map { .init(summary: $0) }, more: kind == "review_limit" ? 5 : nil)
    return epic
}

@Test func eachPositionSaysWhoDefendsIt() throws {
    let disagreement = try #require(piece(disputed()))
    #expect(disagreement.title == "The reviewer and the builder do not agree" && disagreement.subtitle == "Review limit reached · choose one or write")
    #expect(disagreement.options.map(\.title) == ["Go with the reviewer", "Go with the builder", "Let them go on for 5 more reviews"])
    #expect(disagreement.options.map(\.detail) == ["Drop the column", "Clients read it.", "Without your decision"])
    #expect(disagreement.sides == ["reviewer", "author", "more"] && disagreement.both.isEmpty)
}

@Test func theLeadAndAnExtraReviewerAreNamedAndSeveralBlockersAreAList() throws {
    let lead = try #require(piece(disputed("lead_limit", slot: "lead", blockers: ["a", "b"], summary: nil)))
    #expect(lead.title == "The lead reviewer and the builder do not agree" && lead.subtitle.hasPrefix("Lead review limit"))
    #expect(lead.options.map(\.detail).prefix(2) == ["• a\n• b", "The builder left no summary."] && lead.options[0].title == "Go with the lead reviewer")
    #expect(piece(disputed(slot: "security", name: "Security"))?.options[0].title == "Go with Security")
    #expect(lead.options[2].title == "Let them go on with more reviews")
}

@Test func theNumberOfMoreReviewsIsTheOneTheEngineWillGrantAndNotTheEpicsOwnCap() throws {
    var granted = disputed()
    granted.maxReviews = 10 // after an earlier grant
    #expect(piece(granted)?.options[2].title == "Let them go on for 5 more reviews")
    granted.positions?.more = nil // an engine that does not say it
    #expect(piece(granted)?.options[2].title == "Let them go on with more reviews")
}

private func run(_ id: String, _ stage: String, _ harness: String, at: Int, reviewer: String? = nil) throws -> SessionsReply.Session {
    let slot = reviewer.map { #","reviewer":"\#($0)""# } ?? ""
    let json = #"{"executionId":"\#(id)","stage":"\#(stage)","role":"ship"\#(slot),"agent":{"harness":"\#(harness)","model":"m"},"startedAt":\#(at),"status":"finished"}"#
    return try JSONDecoder().decode(SessionsReply.Session.self, from: Data(json.utf8))
}

@Test func bothSidesAreMarkedFromWhoeverBuiltAndWhoeverItIsWithInTheEpicsSessions() throws {
    let sessions = SessionsReply(sessions: [
        try run("s", "ship", "claude", at: 1), try run("r", "review", "codex", at: 2), try run("x", "review", "agy", at: 3, reviewer: "security"),
    ])
    #expect(piece(disputed(), sessions: sessions)?.both == ["claude", "codex"])
    #expect(piece(disputed(slot: "security"), sessions: sessions)?.both == ["claude", "agy"])
    #expect(piece(disputed("lead_limit", slot: "lead"), sessions: sessions)?.both == ["claude"])
}

@MainActor @Test func wordsOrFilesWithNoSidePickedAreADecisionForBothAndClaimNoChoice() throws {
    try withStore { store in
        let answers = store()
        let box = answers.box(ref, stop: "500")
        box.files = [uploaded("/h/a.png")]
        let asked = try #require(piece(disputed()))
        #expect(box.answer(to: asked).side == "more")
        box.files = []
        box.text = "Keep the column"
        #expect(answers.begin(box, piece: asked, at: 1000) == EpicAnswer(text: "Keep the column", side: "more"))
        answers.finished(ref, box, piece: asked, result: .resumed)
        let listed = answers.answers(ref, reply: nil)
        #expect(listed.map(\.side) == ["more"])
        let steps = epicTimeline(.active(disputed()), sessions: nil, reply: nil, answers: listed, answered: true, now: 10000, bundle: english.bundle, locale: english.locale)
        let you = try #require(steps.flatMap(\.answers).first)
        #expect(you.side == "You decided the disagreement" && you.text == "Keep the column")
    }
}

@Test func aDisagreementWithNothingToChooseOrAnEngineThatCannotBeToldKeepsTheCard() {
    var bare = asking("review_limit")
    #expect(piece(bare) == nil && piece(disputed(blockers: [])) == nil)
    #expect(piece(disputed(), canAnswer: false) == nil && piece(disputed(), running: false) == nil)
    bare = disputed("timeout")
    #expect(piece(bare) == nil)
}

@MainActor @Test func aSideAloneIsSentKeptInTheDraftAndShownAboveTheAgentThatAsked() throws {
    try withStore { store in
        let first = store()
        let box = first.box(ref, stop: "500")
        box.side = "more"
        let decision = try #require(piece(disputed()))
        #expect(box.canSend && box.answer(to: decision) == EpicAnswer(side: "more"))
        #expect(store().box(ref, stop: "500").side == "more")
        // the run that asked started after the clock that sends, as under the fixtures' clock
        let run = #"{"executionId":"r1","stage":"review","role":"reviewer","round":2,"agent":{"harness":"codex","model":"m"},"startedAt":9000,"finishedAt":9500,"status":"finished"}"#
        let sessions = SessionsReply(sessions: [try JSONDecoder().decode(SessionsReply.Session.self, from: Data(run.utf8))])
        let asked = try #require(piece(disputed(), sessions: sessions))
        let waiting = epicTimeline(.active(disputed()), sessions: sessions, reply: nil, answering: true, now: 10000, bundle: english.bundle, locale: english.locale)
        #expect(waiting.contains { $0.line == "Your decision gets both going again." })
        let answers = store()
        let sent = answers.box(ref, stop: "500")
        #expect(answers.begin(sent, piece: asked, at: 1000) != nil)
        answers.finished(ref, sent, piece: asked, result: .resumed, bundle: english.bundle, locale: english.locale)
        let listed = answers.answers(ref, reply: nil)
        #expect(listed.map(\.side) == ["more"])
        let steps = epicTimeline(.active(disputed()), sessions: sessions, reply: nil, answers: listed, answered: true, now: 10000, bundle: english.bundle, locale: english.locale)
        let rows = try #require(steps.first { $0.answers.isEmpty == false }).rows
        #expect(rows.map(\.id) == ["you 9000", "r1"])
    }
}

@MainActor @Test func aRequestToFocusTheBoxIsTakenOnceByItsOwnEpic() {
    withStore { make in
        let answers = make()
        answers.askFocus(ref)
        #expect(answers.takeFocus(EpicRef(repo: "acme/web", issue: 13)) == false)
        #expect(answers.isAsked(ref) && answers.takeFocus(ref))
        #expect(answers.takeFocus(ref) == false && answers.isAsked(ref) == false)
    }
}

// MARK: several hosts

@MainActor @Test func eachHostHasItsOwnDraftOfTheSameIssueAndThisMacKeepsItsOldOnes() throws {
    let suite = "epic-answers-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    // as the Mac app wrote it before there were other hosts
    defaults.set(Data(#"{"acme/web#12":{"stop":"500","text":"from before","files":[]}}"#.utf8), forKey: EpicAnswers.key)
    func store() -> EpicAnswers { EpicAnswers(defaults: defaults, carrierFolder: "/tmp/no-carrier", host: { _ in nil }) }
    let there = EpicRef(host: "studio", repo: "acme/web", issue: 12)
    let first = store()
    #expect(first.box(ref, stop: "500").text == "from before" && first.box(there, stop: "500").text.isEmpty)
    first.box(there, stop: "500").text = "over there"

    let second = store()
    #expect(second.box(there, stop: "500").text == "over there")
    // this Mac's epic went on, which says nothing of the other host's
    second.settle(try snapshot([asking(status: .running)], now: 20_000), replies: { _ in nil })
    #expect(store().box(ref, stop: "500").text.isEmpty && store().box(there, stop: "500").text == "over there")
    second.settle(try snapshot([asking(finishedAt: 900)], now: 20_000), host: "studio", replies: { _ in nil })
    #expect(store().box(there, stop: "500").text.isEmpty, "it stopped again there")

    let third = store()
    third.box(there, stop: "500").text = "again"
    third.keep(hosts: ["other"])
    #expect(store().box(there, stop: "500").text.isEmpty, "the host was removed")
}
