import CarrierCore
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
    #expect(["Ajá.", "Sí", "Ok", "Uh-huh."].allSatisfy(isBackchannel))
    #expect(["No", "Sí, pero mandalo a la otra", "Pará", ""].contains(where: isBackchannel) == false)
}

@Test func onlyWordsTakeTheWordFromTheVoice() {
    let saying = ["Hay dos sesiones trabajando en el release."]
    #expect(["Esperá.", "Pará", "No", "Contame de la otra", "Wait", "sí, pero la otra"].allSatisfy { takesTheWord($0, over: saying) })
    #expect(["", "Mm.", "Ajá, claro", "Yeah.", "Tos", "dos sesiones trabajando", "sesiones trabajando en el release y"].contains { takesTheWord($0, over: saying) } == false)
    #expect(isMurmur("Mm.") && isMurmur("") && isMurmur("Sí") == false)
}

@Test func aFirstReadingIsNotTrustedUnlessItIsAWordToCutIn() {
    func readings(_ heard: [String]) -> [Bool] {
        var cutting = CuttingIn()
        return heard.map { cutting.takes($0, over: []) }
    }
    #expect(readings(["Aha.", "I had", "Ajá."]) == [false, false, false])
    #expect(readings(["Y cuándo", "¿Y cuánto falta?"]) == [false, true])
    #expect(readings(["Esperá"]) == [true])
}

@Test func aSentenceCutInTheMiddleWaitsForTheRest() {
    #expect(["Decile a la sesión de", "Mirá el build y", "Tell it that."].allSatisfy(isUnfinished))
    #expect(["Sí", "¿Cómo va?", "Mandale el mensaje a la sesión del release.", ""].contains(where: isUnfinished) == false)
}

@Test func theLanguageOfACallIsTheChosenOneOrTheMacs() {
    #expect(callLanguage(saved: "en", preferred: ["es-AR"]) == "en")
    #expect(callLanguage(saved: "", preferred: ["es-AR"]) == "es")
    #expect(callLanguage(saved: "", preferred: ["fr-FR"]) == "en")
}

@Test func aCallGoesOnInTheLastOnesSessionOnlyForAWhile() throws {
    let minute = 60_000
    func last(quiet: Int, age: Int) throws -> SessionRecord {
        try JSONDecoder().decode(SessionRecord.self, from: Data(#"{"id":"a","agent":"claude","harness":"claude","folder":"/f","title":"t","state":"idle","createdAt":\#(1_000_000_000 - age * minute),"lastActiveAt":\#(1_000_000_000 - quiet * minute),"archived":false,"call":true,"workspace":{"kind":"folder"},"live":false}"#.utf8))
    }
    let now = Date(timeIntervalSince1970: 1_000_000)
    #expect(continuesCall(try last(quiet: 5, age: 60), agent: "claude", now: now))
    #expect(continuesCall(try last(quiet: 5, age: 60), agent: "codex", now: now) == false)
    #expect(continuesCall(try last(quiet: 31, age: 60), agent: "claude", now: now) == false)
    #expect(continuesCall(try last(quiet: 5, age: 241), agent: "claude", now: now) == false)
}
