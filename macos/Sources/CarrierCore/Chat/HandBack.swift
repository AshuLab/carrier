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

    init?(_ event: ChatEvent) {
        guard event.kind == "handback", let session = event.session, let outcome = event.outcome.flatMap(Outcome.init(rawValue:)) else { return nil }
        (self.session, title, run, self.outcome, answer) = (session, event.title ?? "", event.run ?? false, outcome, event.answer ?? "")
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
    public func spoken(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        [words(bundle: bundle, locale: locale), title.isEmpty ? Copy.chatReferenceUntitled(bundle: bundle, locale: locale) : title].joined(separator: ", ")
    }
}
