@testable import CarrierCore
import Testing

@Test func theLanguageOfACallIsTheChosenOneOrTheMacs() {
    #expect(callLanguage(saved: "en", among: callLanguages, preferred: ["es-AR"]) == "en")
    #expect(callLanguage(saved: "", among: callLanguages, preferred: ["es-AR"]) == "es")
    #expect(callLanguage(saved: "", among: callLanguages, preferred: ["fr-FR"]) == "fr")
    #expect(callLanguage(saved: "", among: callLanguages, preferred: ["ja-JP"]) == "en")
    #expect(callLanguage(saved: "de", among: ["es", "en", "fr"], preferred: ["es-AR"]) == "es")
}

@Test func everyLanguageOfACallHasItsPhrases() {
    #expect(Set(callPhrases.keys) == Set(callLanguages))
}

@Test func everyLanguageOfACallHasItsWords() {
    // Spanish and English share the list a language without one of its own would get
    #expect(Set(wordsByLanguage.keys).union(["es", "en"]) == Set(callLanguages))
}

@Test(arguments: [
    ("fr", "Oui.", "Arrête !", "Attends", "Dis à la session de"), ("de", "Genau", "Hör auf", "Warte", "Schau dir den Build an und"),
    ("it", "Certo", "Fermati", "Aspetta", "Guarda la build e"), ("pt", "Tá", "Pare.", "Espera", "Olha a build e"), ("ru", "Угу", "Стой!", "Подожди", "Скажи ему, что"),
])
func theWordsOfALanguageAreHeard(language: String, backchannel: String, stop: String, cutIn: String, unfinished: String) {
    #expect(isBackchannel(backchannel, in: language) && isStopOrder(stop, in: language) && takesTheWord(cutIn, over: [], in: language) && isUnfinished(unfinished, in: language))
    #expect(isStopOrder("Stop.", in: language) && isMurmur("Mm.", in: language))
}

@Test func theWordsOfOneLanguageAreNotHeardInAnother() {
    #expect(["Nada más.", "Una cosa más", "La uno.", "Gracias, che", "Abrí github.com"].contains { isUnfinished($0, in: "es") } == false)
    #expect(takesTheWord("más", over: [], in: "es") == false && isStopOrder("Paré.", in: "es") == false)
    #expect(isMurmur("Um.", in: "pt") == false && isUnfinished("Mach das Licht ein", in: "de") == false)
}
