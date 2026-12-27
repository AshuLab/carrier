import Foundation

/// The languages a call is held in: the ones the listening models and a voice model share.
public enum CallLanguage: String, CaseIterable, Sendable {
    case es, en, fr, de, it, pt, ru
}

/// The language of a call: the chosen one, or the Mac's, when the voice can speak it, or English.
public func callLanguage(saved: String, among: [CallLanguage], preferred: [String] = Locale.preferredLanguages) -> CallLanguage {
    [saved, String(preferred.first?.prefix(2) ?? "")].compactMap(CallLanguage.init(rawValue:)).first(where: among.contains) ?? .en
}

/// What Carrier says by itself in a call. It is here and not in the app's copy, which is only in English and Spanish.
public struct CallPhrases: Sendable {
    public let hello, stopped, allowMe, untitled: String
    public let moments: [String]
    public let notSent, failed, needsYou, finished, sample: @Sendable (String) -> String
}

extension CallLanguage {
    public var phrases: CallPhrases {
        switch self {
        case .es: CallPhrases(
            hello: "Hola.", stopped: "Listo, paré.", allowMe: "Necesito tu permiso para seguir. Puedes contestarlo en la llamada.", untitled: "sin título",
            moments: ["Voy a mirar.", "A ver.", "Un segundo."],
            notSent: { "No pude mandar el mensaje. \($0)" }, failed: { "El proveedor falló. \($0)" },
            needsYou: { "La sesión \($0) necesita tu permiso." }, finished: { "La sesión \($0) terminó." },
            sample: { "Hola, soy \($0). Hay dos sesiones trabajando y una te está esperando." })
        case .en: CallPhrases(
            hello: "Hello.", stopped: "Done, stopped.", allowMe: "I need your permission to go on. You can answer it on the call.", untitled: "with no title",
            moments: ["Let me look.", "Let me see.", "One second."],
            notSent: { "I could not send the message. \($0)" }, failed: { "The provider failed. \($0)" },
            needsYou: { "The session \($0) needs your permission." }, finished: { "The session \($0) finished." },
            sample: { "Hi, I am \($0). Two sessions are working and one is waiting for you." })
        case .fr: CallPhrases(
            hello: "Bonjour.", stopped: "C'est arrêté.", allowMe: "J'ai besoin de ton autorisation pour continuer. Tu peux répondre pendant l'appel.", untitled: "sans titre",
            moments: ["Je regarde.", "Voyons.", "Une seconde."],
            notSent: { "Je n'ai pas pu envoyer le message. \($0)" }, failed: { "Le fournisseur a échoué. \($0)" },
            needsYou: { "La session \($0) a besoin de ton autorisation." }, finished: { "La session \($0) est terminée." },
            sample: { "Bonjour, je suis \($0). Deux sessions travaillent et une t'attend." })
        case .de: CallPhrases(
            hello: "Hallo.", stopped: "Erledigt, angehalten.", allowMe: "Ich brauche deine Erlaubnis, um weiterzumachen. Du kannst im Anruf antworten.", untitled: "ohne Titel",
            moments: ["Ich schaue nach.", "Mal sehen.", "Einen Moment."],
            notSent: { "Ich konnte die Nachricht nicht senden. \($0)" }, failed: { "Der Anbieter ist ausgefallen. \($0)" },
            needsYou: { "Die Sitzung \($0) braucht deine Erlaubnis." }, finished: { "Die Sitzung \($0) ist fertig." },
            sample: { "Hallo, ich bin \($0). Zwei Sitzungen arbeiten und eine wartet auf dich." })
        case .it: CallPhrases(
            hello: "Ciao.", stopped: "Fatto, mi fermo.", allowMe: "Mi serve il tuo permesso per continuare. Puoi rispondere nella chiamata.", untitled: "senza titolo",
            moments: ["Ora guardo.", "Vediamo.", "Un secondo."],
            notSent: { "Non è stato possibile inviare il messaggio. \($0)" }, failed: { "Il fornitore ha dato errore. \($0)" },
            needsYou: { "La sessione \($0) ha bisogno del tuo permesso." }, finished: { "La sessione \($0) è terminata." },
            sample: { "Ciao, sono \($0). Ci sono due sessioni al lavoro e una ti sta aspettando." })
        case .pt: CallPhrases(
            hello: "Olá.", stopped: "Pronto, parei.", allowMe: "Preciso da sua permissão para continuar. Você pode responder na chamada.", untitled: "sem título",
            moments: ["Vou olhar.", "Vamos ver.", "Um segundo."],
            notSent: { "Não consegui enviar a mensagem. \($0)" }, failed: { "O provedor falhou. \($0)" },
            needsYou: { "A sessão \($0) precisa da sua permissão." }, finished: { "A sessão \($0) terminou." },
            sample: { "Olá, eu sou \($0). Há duas sessões trabalhando e uma está esperando por você." })
        case .ru: CallPhrases(
            hello: "Привет.", stopped: "Готово, остановлено.", allowMe: "Чтобы продолжить, нужно твоё разрешение. Ответить можно прямо в звонке.", untitled: "без названия",
            moments: ["Сейчас посмотрю.", "Так, посмотрим.", "Секунду."],
            notSent: { "Не получилось отправить сообщение. \($0)" }, failed: { "Ошибка провайдера. \($0)" },
            needsYou: { "Сессии \($0) нужно твоё разрешение." }, finished: { "Сессия \($0) закончила работу." },
            sample: { "Привет, это \($0). Две сессии работают, а одна ждёт тебя." })
        }
    }
}
