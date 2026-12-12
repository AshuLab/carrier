import Testing

@testable import CarrierCore

@Test func meHasFourStepsAndBotsFiveWithTheIdentitiesStepAfterTheFirst() {
    #expect(FleetSetupFlow.steps(.me) == [.who, .providers, .repos, .summary])
    #expect(FleetSetupFlow.steps(.bots) == [.who, .ids, .providers, .repos, .summary])
    #expect(FleetSetupFlow(mode: .me).total == 4 && FleetSetupFlow(mode: .bots).total == 5)
}

@Test func theFlowAdvancesAndGoesBackAndSaysWhichWayItWent() {
    var flow = FleetSetupFlow(mode: .me)
    #expect(flow.step == .who && flow.position == 1 && flow.isFirst && flow.goBack() == false)
    #expect(flow.advance() && flow.step == .providers && flow.direction == .forward && flow.position == 2)
    #expect(flow.advance() && flow.advance() && flow.step == .summary && flow.isLast && flow.position == 4)
    #expect(flow.advance() == false && flow.step == .summary)
    #expect(flow.goBack() && flow.step == .repos && flow.direction == .back)
}

@Test func skippingIsOfferedFromTheSecondStepUntilTheLastForBothModes() {
    for mode in [FleetMode.me, .bots] {
        var flow = FleetSetupFlow(mode: mode)
        var offered: [Bool] = [flow.skipAvailable]
        while flow.advance() { offered.append(flow.skipAvailable) }
        #expect(offered == (mode == .me ? [false, true, true, false] : [false, true, true, true, false]))
    }
}

@Test func choosingBotsOnTheFirstStepAddsTheIdentitiesStepAndLaterStepsCannotChangeTheMode() {
    var flow = FleetSetupFlow(mode: .me)
    flow.choose(.bots)
    #expect(flow.total == 5 && flow.advance() && flow.step == .ids && flow.position == 2)
    flow.choose(.me)
    #expect(flow.mode == .bots && flow.step == .ids)
    flow.goBack()
    flow.choose(.me)
    #expect(flow.total == 4 && flow.advance() && flow.step == .providers)
}

@Test func theStepIsSaidAsOnboardingSaysIt() {
    var flow = FleetSetupFlow(mode: .bots)
    flow.advance()
    #expect(flow.positionText(bundle: english.bundle, locale: english.locale) == "Step 2 of 5")
}
