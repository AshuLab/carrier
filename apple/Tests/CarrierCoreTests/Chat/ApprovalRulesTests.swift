import Foundation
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

private let shown = Date(timeIntervalSinceReferenceDate: 0)
private let later = shown.addingTimeInterval(approvalIgnoresPressesAfterShown)

@Test func aCardTakesNoPressUntilItHasBeenShownForAWhile() {
    var draft = ApprovalAnswer()
    let never = draft.takesPress(repeated: false, now: later)
    draft.show(now: shown)
    let early = draft.takesPress(repeated: false, now: later.addingTimeInterval(-0.01))
    let due = draft.takesPress(repeated: false, now: later)
    #expect(never == false && early == false && due)
}

@Test func aClockSetBackDoesNotHoldTheCard() {
    var draft = ApprovalAnswer()
    draft.show(now: later)
    let taken = draft.takesPress(repeated: false, now: shown)
    #expect(taken)
}

@Test func theNextCardInPlaceWaitsForItsOwnTime() {
    var first = ApprovalAnswer()
    first.show(now: shown)
    var next = ApprovalAnswer()
    next.show(now: later)
    let answered = first.takesPress(repeated: false, now: later)
    let through = next.takesPress(repeated: false, now: later)
    #expect(answered && through == false)
}

@Test func openingAMinimizedCardAnswersNothingAndStartsItsTimeAgain() {
    var draft = ApprovalAnswer(minimized: true)
    draft.show(now: shown)
    let opening = draft.takesPress(repeated: false, now: later)
    #expect(opening == false && draft.minimized == false)
    let secondTap = draft.takesPress(repeated: false, now: later.addingTimeInterval(0.1))
    let answering = draft.takesPress(repeated: false, now: later.addingTimeInterval(approvalIgnoresPressesAfterShown))
    #expect(secondTap == false && answering)
}

@Test func aRepeatedKeyNeitherOpensNorAnswers() {
    var minimized = ApprovalAnswer(minimized: true)
    let held = minimized.takesPress(repeated: true)
    #expect(held == false && minimized.minimized)
    var open = ApprovalAnswer()
    open.show(now: shown)
    let again = open.takesPress(repeated: true, now: later)
    #expect(again == false)
}
