import Foundation

private let fillers = "mm mmm mhm hm hmm uh huh ah eh oh um"
private let assents = "ok okay yes yeah yep right sure aha"

/// The words a call listens for in one language, as `plainWords` writes them.
struct CallWords: Sendable {
    var backchannels, murmurs, cutIns, unfinished, stops: Set<String>

    init(backchannels: String, murmurs: String, cutIns: String, unfinished: String, stops: [String]) {
        self.backchannels = Set(plainWords(backchannels))
        self.murmurs = Set(plainWords(murmurs))
        self.cutIns = Set(plainWords(cutIns))
        self.unfinished = Set(plainWords(unfinished))
        self.stops = Set(stops.map { plainWords($0).joined(separator: " ") })
    }

    /// With the English words people drop into any language.
    func withEnglish() -> CallWords {
        var words = self
        words.backchannels.formUnion(plainWords(assents + " " + fillers))
        words.murmurs.formUnion(plainWords(fillers))
        words.cutIns.formUnion(plainWords("stop wait listen sorry hold carrier"))
        words.stops.formUnion(["stop", "cancel"])
        return words
    }
}

extension CallLanguage {
    var words: CallWords {
        switch self {
        case .es, .en: spanishAndEnglish
        case .fr: french
        case .de: german
        case .it: italian
        case .pt: portuguese
        case .ru: russian
        }
    }
}

// people mix the two, and the recognizer takes one for the other
// the last backchannels of the first line are how it writes "ajá" and "okey, dale" when it takes them for a third language
private let spanishAndEnglish = CallWords(
    backchannels: "ach ja okej okey dalej da aja dale bien claro si ya \(assents) \(fillers)",
    murmurs: fillers,
    cutIns: "no pero espera esperar esperame para stop basta escucha escuchame perdon disculpa momento carrier wait but listen sorry hold",
    // "si" is not here: without its accent it is also "sí"
    unfinished: "y o pero que porque de del la el los las un una con en al cuando por and or but that because of the an with if to",
    stops: ["para", "para para", "stop", "basta", "frena", "cancela", "cancelar", "detente", "cancel"])

private let french = CallWords(
    backchannels: "oui ouais d'accord super voilà", murmurs: "euh hein",
    cutIns: "non mais attends attendez arrête écoute pardon désolé moment",
    unfinished: "et ou mais que parce de du la le les un une avec dans quand pour",
    stops: ["arrête", "arrête toi", "annule"]
).withEnglish()

private let german = CallWords(
    backchannels: "ja genau gut klar stimmt achso", murmurs: "äh ähm",
    cutIns: "nein aber warte warten stopp halt entschuldigung moment",
    unfinished: "und oder aber dass weil eine mit wenn",
    stops: ["stopp", "halt", "hör auf", "abbrechen"]
).withEnglish()

private let italian = CallWords(
    backchannels: "sì certo esatto bene va capito", murmurs: "ehm",
    cutIns: "no ma aspetta fermo ferma senti ascolta scusa momento",
    unfinished: "e o ma che perché di del il lo la le gli un uno una con quando per",
    stops: ["ferma", "fermati", "basta", "annulla"]
).withEnglish()

private let russian = CallWords(
    backchannels: "да ага угу хорошо ладно понятно ясно так", murmurs: "э эм мм хм",
    cutIns: "нет но подожди погоди стой стоп слушай извини",
    unfinished: "и или но что потому в на с если когда чтобы для",
    stops: ["стоп", "стой", "хватит", "отмена"]
).withEnglish()

private let portuguese: CallWords = {
    var words = CallWords(
        backchannels: "sim tá certo isso beleza entendi", murmurs: "hã",
        cutIns: "não mas espera pera para pare escuta desculpa",
        unfinished: "e ou mas que porque de um uma com quando para em os",
        stops: ["para", "pare", "parar", "chega", "cancela"]
    ).withEnglish()
    // "um" is "one"
    words.backchannels.remove("um")
    words.murmurs.remove("um")
    return words
}()
