import Testing
@testable import CarrierCore

private let sent = ["review the PR", "run the tests", "Deploy to staging", "Deploy to production", "summarize today"]

@Test func upBringsTheNewestAndThenGoesBackOneByOne() {
    var recall = PromptRecall()
    #expect(recall.older(text: "", sent: sent) == "summarize today")
    #expect(recall.older(text: "summarize today", sent: sent) == "Deploy to production")
    #expect(recall.place?.back == 1 && recall.place?.of == 5)
    #expect(recall.walking)
}

@Test func upStopsAtTheOldestAndDownReturnsTheDraftPastTheNewest() {
    var recall = PromptRecall()
    _ = recall.older(text: "half a thought", sent: ["a", "b"]) // with text typed this is a prefix search: nothing begins with it
    #expect(recall.walking == false)
    var walk = PromptRecall()
    #expect(walk.older(text: "", sent: ["a", "b"]) == "b")
    #expect(walk.older(text: "b", sent: ["a", "b"]) == "a")
    #expect(walk.older(text: "a", sent: ["a", "b"]) == nil)
    #expect(walk.newer() == "b")
    #expect(walk.newer() == "")
    #expect(walk.walking == false)
}

@Test func theTextTypedIsWhatDownAndEscapeBringBack() {
    var recall = PromptRecall()
    #expect(recall.older(text: "Deploy", sent: sent) == "Deploy to production")
    #expect(recall.cancel() == "Deploy")
    #expect(recall.walking == false)
    #expect(recall.older(text: "Deploy", sent: sent) == "Deploy to production")
    #expect(recall.newer() == "Deploy")
}

@Test func theTextTypedSelectsByPrefixWithoutCaringAboutCapitals() {
    var recall = PromptRecall()
    #expect(recall.older(text: "deploy", sent: sent) == "Deploy to production")
    #expect(recall.place?.of == 2 && recall.place?.back == 0)
    #expect(recall.older(text: "Deploy to production", sent: sent) == "Deploy to staging")
    #expect(recall.older(text: "Deploy to staging", sent: sent) == nil)
    #expect(recall.newer() == "Deploy to production")
}

@Test func blanksAndMessagesRepeatedRightAfterThemselvesAreNotVisitedTwice() {
    var recall = PromptRecall()
    #expect(recall.older(text: "", sent: ["a", "a", "  ", "b", "b"]) == "b")
    #expect(recall.older(text: "b", sent: ["a", "a", "  ", "b", "b"]) == "a")
    #expect(recall.older(text: "a", sent: ["a", "a", "  ", "b", "b"]) == nil)
}

@Test func typingOverARecalledMessageEndsTheWalkButTheWalksOwnWriteDoesNot() {
    var recall = PromptRecall()
    _ = recall.older(text: "", sent: sent)
    recall.changed(to: "summarize today")
    #expect(recall.walking)
    recall.rewritten(as: "summarize today!")
    recall.changed(to: "summarize today!")
    #expect(recall.walking)
    recall.changed(to: "summarize today!!")
    #expect(recall.walking == false)
    #expect(recall.newer() == nil)
}

@Test func withNothingSentUpDoesNothing() {
    var recall = PromptRecall()
    #expect(recall.older(text: "", sent: []) == nil)
    #expect(recall.walking == false)
}

@Test func olderMessagesAddedMidWalkKeepThePlaceAndTheWalkGoesOnIntoThem() {
    var recall = PromptRecall()
    #expect(recall.older(text: "", sent: ["c", "d"]) == "d")
    #expect(recall.older(text: "d", sent: ["c", "d"]) == "c")
    #expect(recall.older(text: "c", sent: ["c", "d"]) == nil)
    // the session read two more from its past: Up at the oldest held goes one more back, and Down returns the way it came
    recall.extend(sent: ["a", "b", "c", "d"])
    #expect(recall.place?.back == 1 && recall.place?.of == 4)
    #expect(recall.older(text: "c", sent: ["a", "b", "c", "d"]) == "b")
    #expect(recall.newer() == "c")
}
