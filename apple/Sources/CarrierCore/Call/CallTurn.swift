import Foundation

/// What a call is doing, as the sidebar says it.
public enum CallPhase: Equatable, Sendable {
    case preparing, calling, listening, hearing, thinking, speaking, muted, stopped(String)

    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .preparing: Copy.callsPreparing(bundle: bundle, locale: locale)
        case .calling: Copy.callsCalling(bundle: bundle, locale: locale)
        // the mark moves with the voice: the word does not change each time the person takes a breath
        case .listening, .hearing: Copy.callsListening(bundle: bundle, locale: locale)
        case .thinking: Copy.callsThinking(bundle: bundle, locale: locale)
        case .speaking: Copy.callsSpeaking(bundle: bundle, locale: locale)
        case .muted: Copy.callsMuted(bundle: bundle, locale: locale)
        case .stopped(let reason): Copy.callsStopped(reason: reason, bundle: bundle, locale: locale)
        }
    }
}

/// Keeps the phase from flickering: a voice, the person's or the call's, shows at once, and the quiet phases only when they last, so the gap between two sentences is not one.
public struct SteadyPhase: Sendable {
    public static let wait = 0.35
    public private(set) var shown: CallPhase
    private var next: (phase: CallPhase, since: Date)?

    public init(_ shown: CallPhase) { self.shown = shown }

    public mutating func show(_ phase: CallPhase, at now: Date) {
        if phase == shown { return next = nil }
        if next?.phase != phase { next = (phase, now) }
        let quiet = phase == .listening || phase == .thinking
        guard quiet == false || now.timeIntervalSince(next!.since) >= Self.wait else { return }
        (shown, next) = (phase, nil)
    }
}

/// The languages a call is held in: the ones Carrier's own phrases are written in.
public let callLanguages = ["es", "en"]

/// The language of a call: the chosen one, or the Mac's when it is one of them, or English.
public func callLanguage(saved: String, preferred: [String] = Locale.preferredLanguages) -> String {
    if callLanguages.contains(saved) { return saved }
    return preferred.first.map { String($0.prefix(2)) }.flatMap { callLanguages.contains($0) ? $0 : nil } ?? "en"
}

private func plainWords(_ heard: String) -> [String] {
    heard.lowercased().folding(options: .diacriticInsensitive, locale: nil).split { $0.isLetter == false }.map(String.init)
}

// the last ones are how the recognizer writes "ajá" and "okey, dale" when it takes them for another language
private let backchannels: Set = ["ach", "ja", "okej", "okey", "dalej", "da", "aja", "aha", "mm", "mmm", "mhm", "hm", "hmm", "uh", "huh", "ah", "eh", "oh", "um", "ok", "okay", "dale", "bien", "claro", "si", "ya", "yes", "yeah", "yep", "right", "sure"]
private let murmurs: Set = ["mm", "mmm", "mhm", "hm", "hmm", "uh", "huh", "ah", "eh", "oh", "um"]
private let calls: Set = ["no", "pero", "espera", "esperar", "esperame", "para", "stop", "basta", "escucha", "escuchame", "perdon", "disculpa", "momento", "carrier", "wait", "but", "listen", "sorry", "hold"]

/// Whether what was heard over the voice only says "I am following", which does not take the word from it.
public func isBackchannel(_ heard: String) -> Bool {
    let words = plainWords(heard)
    return words.isEmpty == false && words.allSatisfy(backchannels.contains)
}

/// Whether what was heard is no word at all: what a cough or a chair is written as.
public func isMurmur(_ heard: String) -> Bool { plainWords(heard).allSatisfy(murmurs.contains) }

/// Whether what was heard over the voice takes the word from it: two words that say something, or one of the ones used to cut in. A noise is written as nothing or as a lone word, and the voice's own echo as words it is saying.
public func takesTheWord(_ heard: String, over saying: [String]) -> Bool {
    if isStopOrder(heard) { return true }
    let words = plainWords(heard)
    let said = Set(saying.flatMap(plainWords))
    let own = words.filter { backchannels.contains($0) == false && said.contains($0) == false }
    if own.isEmpty { return false }
    // most of it is what the voice is saying
    if words.count > 2, own.count * 3 < words.count { return false }
    return words.count >= 2 || calls.contains(words[0])
}

/// Follows what is understood of the person while they talk over the voice. Half a second of sound is often written wrong ("ajá" as "I had"), so it takes two readings in a row that share a word; one of the words used to cut in is enough by itself.
public struct CuttingIn: Sendable {
    private var before: Set<String> = []

    public init() {}

    public mutating func takes(_ heard: String, over saying: [String]) -> Bool {
        let words = plainWords(heard)
        defer { before = Set(words) }
        guard takesTheWord(heard, over: saying) else { return false }
        return isStopOrder(heard) || calls.contains(words[0]) || before.isDisjoint(with: words) == false
    }
}

/// Whether what was heard stops in the middle of a sentence: the person is thinking, and the rest is worth a wait.
public func isUnfinished(_ heard: String) -> Bool {
    if heard.hasSuffix("?") || heard.hasSuffix("!") { return false }
    // "si" is not here: without its accent it is also "sí"
    return plainWords(heard).last.map {
        ["y", "o", "pero", "que", "porque", "de", "del", "la", "el", "los", "las", "un", "una", "con", "en", "al", "cuando", "por", "and", "or", "but", "that", "because", "of", "the", "an", "with", "if", "to"].contains($0)
    } ?? false
}

/// Whether a call goes on in the session of the last one: the same provider, hung up a short while ago, and not so old that all it holds makes each answer slower and dearer.
public func continuesCall(_ last: SessionRecord, agent: String, now: Date) -> Bool {
    let (quiet, age) = (now.timeIntervalSince1970 * 1000 - Double(last.lastActiveAt), now.timeIntervalSince1970 * 1000 - Double(last.createdAt))
    return last.agent == agent && quiet < 30 * 60_000 && age < 4 * 3_600_000
}
