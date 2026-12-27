@testable import CarrierCore
import Testing

@Test func theLanguageOfACallIsTheChosenOneOrTheMacs() {
    #expect(callLanguage(saved: "en", among: CallLanguage.allCases, preferred: ["es-AR"]) == .en)
    #expect(callLanguage(saved: "", among: CallLanguage.allCases, preferred: ["es-AR"]) == .es)
    #expect(callLanguage(saved: "", among: CallLanguage.allCases, preferred: ["fr-FR"]) == .fr)
    #expect(callLanguage(saved: "", among: CallLanguage.allCases, preferred: ["ja-JP"]) == .en)
    #expect(callLanguage(saved: "de", among: [.es, .en, .fr], preferred: ["es-AR"]) == .es)
}

@Test(arguments: [
    (CallLanguage.fr, "Oui.", "Arrête !", "Attends", "Dis à la session de"), (CallLanguage.de, "Genau", "Hör auf", "Warte", "Schau dir den Build an und"),
    (CallLanguage.it, "Certo", "Fermati", "Aspetta", "Guarda la build e"), (CallLanguage.pt, "Tá", "Pare.", "Espera", "Olha a build e"), (CallLanguage.ru, "Угу", "Стой!", "Подожди", "Скажи ему, что"),
])
func theWordsOfALanguageAreHeard(language: CallLanguage, backchannel: String, stop: String, cutIn: String, unfinished: String) {
    #expect(isBackchannel(backchannel, in: language) && isStopOrder(stop, in: language) && takesTheWord(cutIn, over: [], in: language) && isUnfinished(unfinished, in: language))
    #expect(isStopOrder("Stop.", in: language) && isMurmur("Mm.", in: language))
}

@Test func theWordsOfOneLanguageAreNotHeardInAnother() {
    #expect(["Nada más.", "Una cosa más", "La uno.", "Gracias, che", "Abrí github.com"].contains { isUnfinished($0, in: .es) } == false)
    #expect(takesTheWord("más", over: [], in: .es) == false && isStopOrder("Paré.", in: .es) == false)
    #expect(isMurmur("Um.", in: .pt) == false && isUnfinished("Mach das Licht ein", in: .de) == false)
}
