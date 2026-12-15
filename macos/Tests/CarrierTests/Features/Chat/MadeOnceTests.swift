import Testing
@testable import Carrier

// A conversation's model is made once while the view lives: a `State` takes its first value at every pass of the parent's body, so the model is made in a holder
// that makes it the first time it is asked for (`ConversationView.made`), and a pass of the parent makes a holder and not a model.

@MainActor @Test func theValueIsMadeOnTheFirstAskAndOnlyOnce() {
    var made = 0
    let once = MadeOnce { () -> Int in
        made += 1
        return made
    }
    #expect(once.isMade == false && made == 0)
    #expect(once.value == 1 && once.value == 1 && once.isMade)
    #expect(made == 1)
}

@MainActor @Test func aPassOfTheParentMakesAHolderAndNotTheModel() {
    var made = 0
    // what `State(initialValue:)` is given at each pass: nothing is made until the body asks
    let passes = (0..<5).map { _ in MadeOnce { () -> Int in made += 1; return made } }
    #expect(passes.count == 5 && made == 0)
    #expect(passes[0].value == 1 && passes[0].value == 1)
    #expect(made == 1)
}
