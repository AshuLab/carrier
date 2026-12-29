import Foundation

/// What came back from a session this chat created or a provider run it started, as the host says it with a `handback` event at the moment it happens (docs/macos/chat.md): the end of the first task, well or not, or an approval
/// the session starts waiting for. The feed draws it as its own row, where the event falls, so two that answer in reverse order show in that order.
public struct HandBack: Equatable {
    public enum Outcome: String, Equatable { case answered = "ok", failed, needsYou = "needs_you" }

    /// The session or run it is about.
    public let session: String
    /// Its title when it ended or asked.
    public let title: String
    /// A provider run, which is opened read-only, and not a created session.
    public let run: Bool
    public let outcome: Outcome
    /// What it answered or why it failed, or the command or question it waits for the person to approve.
    public let answer: String
    /// Where the session is, when not on this chat's host.
    public let serverId: String?
    public let hostName: String?
    /// Whether this chat has the answer, as the events after the row say it (`chatFeed`); nil for a row that asks for the person and for an answer there is nothing to read in.
    public internal(set) var reading: Reading?

    /// The answer of an end, in this chat: the wake is owed and has not come (`pending`), a `session_wait` or `provider_run_wait` of this chat still holds it (`waiting`), the agent has it, from the wake or from a wait (`read`),
    /// nobody told the agent (`unread`: the creator was archived when it ended, or the wake failed), or the person sent it (`sent`).
    public enum Reading: Equatable { case pending, waiting, read, unread, sent }

    init?(_ event: ChatEvent) {
        guard event.kind == "handback", let session = event.session, let outcome = event.outcome.flatMap(Outcome.init(rawValue:)) else { return nil }
        (self.session, title, run, self.outcome, answer) = (session, event.title ?? "", event.run ?? false, outcome, event.answer ?? "")
        (serverId, hostName) = (event.serverId, event.host)
        reading = outcome == .needsYou ? nil : .pending
    }

    /// The codes of the notices the host leaves in a creator it cannot wake for the same end (an archived one, or one that waited with `session_wait`): the row says it, so they are not a line of their own.
    static let endNotices = Set(["created", "run"].flatMap { who in ["Finished", "Failed"].map { "session.notice.\(who)\($0)" } })

    /// "Answered", "Failed" or "Needs you".
    public func words(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch outcome {
        case .answered: Copy.chatHandBackAnswered(bundle: bundle, locale: locale)
        case .failed: Copy.chatFailed(bundle: bundle, locale: locale)
        case .needsYou: Copy.chatDelegationNeedsYou(bundle: bundle, locale: locale)
        }
    }

    /// What the button says and does: "Open session" for a created session, "View run" for a provider run.
    public func openWords(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        run ? Copy.chatHandBackViewRun(bundle: bundle, locale: locale) : Copy.chatReferenceOpen(bundle: bundle, locale: locale)
    }

    /// What VoiceOver says of the row, and announces when it arrives: how it came back and from which session.
    public func spoken(on place: HostPlace? = nil, bundle: Bundle? = nil, locale: Locale = .current) -> String {
        [words(bundle: bundle, locale: locale), title.isEmpty ? Copy.chatReferenceUntitled(bundle: bundle, locale: locale) : title, place.map { Copy.chatReferenceOnHost(host: $0.name, bundle: bundle, locale: locale) }].compactMap { $0 }.joined(separator: ", ")
    }

    /// What the row says of this chat and the answer: "This chat is waiting for it", "Read in this chat" or "Sent to this chat"; nil while the wake is owed, and for what the button covers ("Read it in this chat").
    public func readingWords(bundle: Bundle? = nil, locale: Locale = .current) -> String? {
        switch reading {
        case .waiting: Copy.chatHandBackWaiting(bundle: bundle, locale: locale)
        case .read: Copy.chatHandBackRead(bundle: bundle, locale: locale)
        case .sent: Copy.chatHandBackSent(bundle: bundle, locale: locale)
        case .pending, .unread, nil: nil
        }
    }

    /// What the button says and does for an answer nobody has read: "Read it in this chat".
    public func readWords(bundle: Bundle? = nil, locale: Locale = .current) -> String { Copy.chatHandBackReadIt(bundle: bundle, locale: locale) }

    /// The message of the person the button sends: which session or run this chat started answered or failed, by its title, and the answer. The one place it is made: the button sends it and the feed knows it is sent when a message of the person is it (`carries`).
    public func message(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        let name = title.isEmpty ? Copy.chatReferenceUntitled(bundle: bundle, locale: locale) : title
        return outcome == .failed
            ? Copy.chatHandBackMessageFailed(title: name, answer: answer, bundle: bundle, locale: locale)
            : Copy.chatHandBackMessageAnswered(title: name, answer: answer, bundle: bundle, locale: locale)
    }

    /// The languages the button's message may have been sent in, whatever the language is now.
    private static var sentIn: [(bundle: Bundle, locale: Locale)] { ["en", "es"].map { (Copy.bundle($0), Locale(identifier: $0)) } }

    /// Whether a message of the person is the one the button sends, in either language: a message that only holds the answer (a short "ok" in another) is not.
    func carries(_ message: ChatEvent) -> Bool {
        guard message.kind == "user", message.parentCallId == nil, message.from == nil, answer.isEmpty == false, let text = message.text?.trimmingCharacters(in: .whitespacesAndNewlines) else { return false }
        return Self.sentIn.contains { self.message(bundle: $0.bundle, locale: $0.locale).trimmingCharacters(in: .whitespacesAndNewlines) == text }
    }
}
