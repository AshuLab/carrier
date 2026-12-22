import Testing
@testable import CarrierCore

private let card = ApprovalCard.fixture("question")!
private let first = card.questions[0].question
private let second = card.questions[1].question

@Test func onePickMovesOnAndSeveralPicksWaitForForward() {
    var draft = ApprovalAnswer()
    #expect(card.needsForward(draft) == false)
    card.pick(1, in: &draft)
    #expect(draft.step == 1 && card.needsForward(draft) && card.isComplete(draft) == false)
    #expect(card.forward(&draft) == nil && draft.step == 1)
    card.pick(2, in: &draft)
    card.pick(0, in: &draft)
    card.pick(1, in: &draft)
    card.pick(1, in: &draft)
    #expect(draft.step == 1)
    #expect(card.forward(&draft) == [first: "LogChevron", second: "The tools group, Setup"])
}

@Test func otherWaitsForTheOwnWordsAndTheyComeAfterThePicks() {
    var draft = ApprovalAnswer()
    card.pick(2, in: &draft)
    #expect(draft.step == 0 && card.pickedOther(draft) && card.needsForward(draft) && card.isComplete(draft) == false)
    draft[own: 0] = "  mine  "
    #expect(card.answerText(draft, question: 0) == "mine")
    #expect(card.forward(&draft) == nil && draft.step == 1)
    card.pick(3, in: &draft)
    card.pick(0, in: &draft)
    draft[own: 1] = "also this"
    #expect(card.forward(&draft) == [first: "mine", second: "The tools group, also this"])
    card.back(&draft)
    #expect(draft.step == 0 && card.answerText(draft, question: 0) == "mine")
    card.back(&draft)
    #expect(draft.step == 0)
}

@Test func theAllowAndDeclineChoicesAreTheProvidersOwn() {
    let permission = ApprovalCard.fixture("permission")!
    #expect(permission.allowChoice == "accept" && permission.declineChoice == "decline")
    #expect(card.step(of: ApprovalAnswer(step: 9)) == 1)
}

@Test func aPlanAsksToBeApprovedAndAnyOtherToolToBeAllowed() {
    #expect(ApprovalCard.fixture("plan")?.question == Copy.chatApprovalPlan())
    #expect(ApprovalCard.fixture("permission")?.question == Copy.chatApprovalAllow(tool: "Bash"))
}

@Test func aMinimizedCardOnlyOpensOnAKeyAndTheNextPressAnswers() {
    var draft = ApprovalAnswer(minimized: true)
    let opening = draft.takesPress(repeated: false)
    #expect(opening == false && draft.minimized == false)
    let answering = draft.takesPress(repeated: false)
    #expect(answering)
}

@Test func aRepeatedKeyNeitherOpensNorAnswers() {
    var minimized = ApprovalAnswer(minimized: true)
    let held = minimized.takesPress(repeated: true)
    #expect(held == false && minimized.minimized)
    var open = ApprovalAnswer()
    let again = open.takesPress(repeated: true)
    #expect(again == false)
}
