import Foundation

/// Walking back through the messages the person sent with the arrow keys, as a shell does: Up brings the one before, Down the one after, and past the
/// newest the text that was being typed comes back. Pure state, so the rules are tested without a screen; the message box asks it and writes what it answers.
///
/// With some text typed when the walk starts, only the messages that begin with it are visited (capitals ignored), so a word typed and Up finds the
/// last message that began with it. Typing anything over a recalled message ends the walk and the text is the new draft.
public struct PromptRecall: Equatable, Sendable {
    /// The messages being walked, newest first, kept as they were when the walk started so a new one arriving does not shift the position; older ones are added at the end (`extend`).
    private var entries: [String] = []
    /// What the walk filters by (capitals ignored); nil when it visits every message.
    private var start: String?
    /// The indexes of `entries` the walk visits: all of them, or those that begin with what was typed.
    private var visits: [Int] = []
    /// The place in `visits` of the message shown, newest first; nil when no walk is under way.
    private var at: Int?
    /// What was in the box when the walk started, which Down past the newest and Escape bring back.
    private var draft = ""
    /// The text the walk last put in the box: a change of the box that is not this one is the person typing.
    public private(set) var shown: String?

    public init() {}

    /// Whether a walk is under way.
    public var walking: Bool { at != nil }

    /// How many steps back from the newest the shown message is (0 for the newest) and how many are visited; nil when no walk is under way.
    public var place: (back: Int, of: Int)? {
        guard let at else { return nil }
        return (at, visits.count)
    }

    /// Up: the text of the message before the one shown (the newest when none is), nil when there is none to go to. `sent` is every message of the
    /// session, oldest first; blank ones and ones repeated right after themselves are not visited twice.
    public mutating func older(text: String, sent: [String]) -> String? {
        if at == nil {
            entries = Self.walkable(sent)
            draft = text
            start = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : text.lowercased()
            visits = visiting()
            guard visits.isEmpty == false else { return nil }
            at = 0
        } else if let current = at, current + 1 < visits.count {
            at = current + 1
        } else {
            return nil
        }
        return put(entries[visits[at!]])
    }

    /// Older messages came (the session read more of its past): `sent` is the same list as before with earlier messages in front, and the place in the walk stays where it is.
    public mutating func extend(sent: [String]) {
        guard at != nil else { return }
        entries = Self.walkable(sent)
        visits = visiting()
    }

    private func visiting() -> [Int] { entries.indices.filter { index in start.map { entries[index].lowercased().hasPrefix($0) } ?? true } }

    /// Down: the text of the message after the one shown, or the draft past the newest, which ends the walk; nil when no walk is under way.
    public mutating func newer() -> String? {
        guard let current = at else { return nil }
        if current > 0 {
            at = current - 1
            return put(entries[visits[current - 1]])
        }
        return leave()
    }

    /// Escape: the draft, ending the walk; nil when no walk is under way.
    public mutating func cancel() -> String? { at == nil ? nil : leave() }

    /// The box changed to `text`: a change that is not the walk's own ends it, and what is typed stays as it is.
    public mutating func changed(to text: String) {
        if at != nil, text != shown { reset() }
    }

    /// What the walk put in the box was rewritten in it (a message with pasted texts turns into cards): that is the text now, not the person typing.
    public mutating func rewritten(as text: String) { if at != nil { shown = text } }

    /// Ends the walk, leaving the text as it is (a send).
    public mutating func reset() { self = PromptRecall() }

    private mutating func put(_ text: String) -> String {
        shown = text
        return text
    }

    private mutating func leave() -> String {
        let back = draft
        reset()
        return back
    }

    /// `sent` newest first, with the blank ones and the ones repeated right after themselves left out.
    private static func walkable(_ sent: [String]) -> [String] {
        var out: [String] = []
        for message in sent.reversed() where message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false && message != out.last { out.append(message) }
        return out
    }
}
