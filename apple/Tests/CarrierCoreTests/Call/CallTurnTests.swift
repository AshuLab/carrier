@testable import CarrierCore
import Foundation
import Testing

@Test func aShortSilenceBetweenSentencesDoesNotChangeThePhase() {
    let start = Date(timeIntervalSince1970: 0)
    var steady = SteadyPhase(.speaking)
    steady.show(.thinking, at: start)
    steady.show(.speaking, at: start + 0.2)
    steady.show(.thinking, at: start + 0.3)
    steady.show(.thinking, at: start + 0.5)
    #expect(steady.shown == .speaking)
    steady.show(.thinking, at: start + 0.7)
    #expect(steady.shown == .thinking)
    steady.show(.hearing, at: start + 0.71)
    #expect(steady.shown == .hearing)
}

@Test func aCallTellsAWordOfAttentionFromAnInterruption() {
    #expect(["Ajá.", "Sí", "Ok", "Uh-huh."].allSatisfy { isBackchannel($0, in: "es") })
    #expect(["No", "Sí, pero mandalo a la otra", "Pará", ""].contains { isBackchannel($0, in: "es") } == false)
}

@Test func onlyWordsTakeTheWordFromTheVoice() {
    let saying = ["Hay dos sesiones trabajando en el release."]
    #expect(["Esperá.", "Pará", "No", "Contame de la otra", "Wait", "sí, pero la otra"].allSatisfy { takesTheWord($0, over: saying, in: "es") })
    #expect(["", "Mm.", "Ajá, claro", "Yeah.", "Tos", "dos sesiones trabajando", "sesiones trabajando en el release y"].contains { takesTheWord($0, over: saying, in: "es") } == false)
    #expect(isMurmur("Mm.", in: "es") && isMurmur("", in: "es") && isMurmur("Sí", in: "es") == false)
}

@Test func aFirstReadingIsNotTrustedUnlessItIsAWordToCutIn() {
    func readings(_ heard: [String]) -> [Bool] {
        var cutting = CuttingIn(in: "es")
        return heard.map { cutting.takes($0, over: []) }
    }
    #expect(readings(["Aha.", "I had", "Ajá."]) == [false, false, false])
    #expect(readings(["Y cuándo", "¿Y cuánto falta?"]) == [false, true])
    #expect(readings(["Esperá"]) == [true])
}

@Test func aSentenceCutInTheMiddleWaitsForTheRest() {
    #expect(["Decile a la sesión de", "Mirá el build y", "Tell it that."].allSatisfy { isUnfinished($0, in: "es") })
    #expect(["Sí", "¿Cómo va?", "Mandale el mensaje a la sesión del release.", ""].contains { isUnfinished($0, in: "es") } == false)
}

@Test func aFailedTurnIsToldOnce() {
    let (asked, error, end) = (ChatEvent(id: 1, at: 0, kind: "user", text: "a"), ChatEvent(id: 2, at: 0, kind: "error", text: "no quota"), ChatEvent(id: 3, at: 0, kind: "turn_end", outcome: "error"))
    #expect(callFailure([asked, error, end], after: 1) == "no quota")
    // its end is read later than the error
    #expect(callFailure([asked, error, end], after: 2) == nil)
    #expect(callFailure([asked, end], after: 1) == "")
    #expect(callFailure([asked, error, end], after: 3) == nil)
    #expect(callFailure([asked, ChatEvent(id: 3, at: 0, kind: "turn_end", outcome: "ok")], after: 1) == nil)
}
