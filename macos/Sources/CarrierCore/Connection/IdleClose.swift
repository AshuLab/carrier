import Foundation

// How long a session that nobody opens keeps its agent running: the sessions service's `idleCloseMinutes` in `sessions.json`, written the way the worktree start is
// (WorktreeStart.swift). The host reads the file every few seconds, so a save is used with no restart, from the next time a session is named.

/// `idleCloseMinutes` of `sessions.json`: the minutes an idle session that no request names stays open before the host closes its agent. The session stays
/// in the list as asleep and wakes with the next message; the one on screen is read all the time and stays.
public enum IdleClose: Int, CaseIterable, Equatable, Sendable {
    case tenMinutes = 10, thirtyMinutes = 30, oneHour = 60

    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .tenMinutes: Copy.choiceIdleCloseTenMinutes(bundle: bundle, locale: locale)
        case .thirtyMinutes: Copy.choiceIdleCloseThirtyMinutes(bundle: bundle, locale: locale)
        case .oneHour: Copy.choiceIdleCloseOneHour(bundle: bundle, locale: locale)
        }
    }
}

/// The host's default (src/sessions/config.ts); a value equal to it is left out of the file.
public let defaultIdleClose = IdleClose.tenMinutes
