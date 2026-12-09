import Foundation

/// What starting a session from the command palette came to: the id to select, or the reason it did not start, in the draft's words.
public enum PaletteStart: Equatable {
    /// The id of the session and the host it started on: the key to select is built from both.
    case started(SessionKey)
    case refused(String)
}

extension NewSessionModel {
    /// Why this draft would not start a session now, in the words the draft shows under its Send button and in its notices; nil when nothing stops it.
    /// A project that works in a worktree stops when `git` is missing: the draft would fall back to the base folder, the palette will not choose that for the person.
    public var startBlocker: String? {
        if noHostAnswers { return noHostNotice }
        if hostOlder { return olderHostNotice }
        if let reason = noAgentReason { return reason }
        if gitMissing, workspace?.offersWorktree == true, (projectDefaults.workIn ?? workIn()) == .newWorktree { return gitMissingReason(bundle: bundle, locale: locale) }
        return canSend ? nil : Copy.newSessionSendHelp(bundle: bundle, locale: locale)
    }

    /// The palette's way of sending: this model is the palette's own (never the app's draft, which `send` would blank), so it opens the project's draft
    /// the way the view does (`start(in:)`, `load`, `loadOptions`), writes the message in it and sends the plan the draft would send, or says why not.
    public func startSession(in path: String, host: String, text message: String) async -> PaletteStart {
        start(in: path, host: host)
        opened(from: .home)
        // a folder is a folder of one host: when that host does not answer, the draft is not made on another
        guard hostId == host else { return .refused(Copy.newSessionHostNotAnswering(host: hosts?.resolve(host)?.name ?? host, bundle: bundle, locale: locale)) }
        await load()
        await loadOptions()
        text = message
        if let reason = startBlocker { return .refused(reason) }
        if let id = await send() { return .started(SessionKey(host: host, id: id)) }
        // the host was older than it said, or refused the open: the draft says it in `refusal`
        return .refused(startBlocker ?? refusal?.shown(bundle: bundle, locale: locale) ?? Copy.newSessionSendHelp(bundle: bundle, locale: locale))
    }

    /// Hands the first message of a session another draft opened to this one, which the conversation of the app asks for.
    public func keep(firstMessage message: String, of id: String) { firstMessages[id] = message }
}
