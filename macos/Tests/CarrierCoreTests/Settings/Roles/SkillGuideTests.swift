import Foundation
import Testing

@testable import CarrierCore

// The sheet a stage's info button opens (`SkillGuide`): every kind of stage has its three boxes, and the stages of a role's sheets are the ones its Skills group lists (`RoleSlot.skillStages`). The words themselves are looked at, not tested.

private let json = """
{"profiles": {"a": {"kind": "gh"}},
 "agents": {"author": {"profile": "a", "provider": "claude", "model": "m"}, "reviewer": {"profile": "a", "provider": "claude", "model": "m"}, "leadReviewer": {"profile": "a", "provider": "claude", "model": "m"},
            "extraReviewers": {"x": {"type": "t", "name": "X", "profile": "a", "provider": "codex", "model": "m"}}}}
"""

private func rows(_ language: (bundle: Bundle, locale: Locale)) throws -> [RoleRow] {
    try #require(rolesPage(config: Data(json.utf8), providers: nil, bots: ForgeBots(names: []), bundle: language.bundle, locale: language.locale)).rows
}

@Test(arguments: [english, spanish]) func everyKindOfStageHasItsThreeBoxesAndOnlyTheMiddleOneIsWritten(language: (bundle: Bundle, locale: Locale)) {
    for stage in SkillStage.allCases {
        let boxes = stage.guideBoxes(bundle: language.bundle, locale: language.locale)
        #expect(boxes.map(\.kind) == [.gives, .writes, .expects])
        #expect(boxes.allSatisfy { $0.title.isEmpty == false && $0.lines.isEmpty == false && $0.lines.allSatisfy { $0.isEmpty == false } })
        #expect(boxes.map(\.written) == [false, true, false])
    }
}

@Test(arguments: [english, spanish]) func theSheetsOfARoleAreTheStagesItsSkillsGroupLists(language: (bundle: Bundle, locale: Locale)) throws {
    let found = try rows(language)
    #expect(found.map(\.slot) == [.author, .reviewer, .extra(key: "x"), .lead])
    for row in found {
        let guides = row.guides(bundle: language.bundle, locale: language.locale)
        #expect(guides.map(\.stage) == row.slot.skillStages)
        #expect(guides.map(\.title) == row.resolvedStages(bundle: language.bundle, locale: language.locale).map(\.stage.title))
        #expect(guides.allSatisfy { $0.boxes.count == 3 })
    }
    // the author's two stages are ship and fix, every other role's review and post
    #expect(found.map { $0.guides().map(\.stage) } == [[.ship, .fix], [.review, .publish], [.review, .publish], [.review, .publish]])
}

@Test func theBoxesAreTitledInEachLanguage() {
    #expect(SkillStage.fix.guideBoxes(bundle: english.bundle, locale: english.locale).map(\.title) == ["What Carrier gives the agent", "What your skill does", "What Carrier expects back"])
    #expect(SkillStage.fix.guideBoxes(bundle: spanish.bundle, locale: spanish.locale).map(\.title) == ["Lo que Carrier da al agente", "Lo que hace tu skill", "Lo que Carrier espera de vuelta"])
}
