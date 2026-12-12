import Foundation

// What a session changed and the pull request it opened, as plain values (split from `Sessions.swift`).

/// The lines a session changed, counted by git on this Mac.
public struct SessionDiff: Equatable, Decodable, Sendable {
    public var added: Int
    public var removed: Int

    public init(added: Int, removed: Int) { (self.added, self.removed) = (added, removed) }
}

/// A pull request's state on GitHub, and how its checks went (nil when it has none).
public enum PullRequestState: String, Equatable, Decodable, Sendable { case open, draft, merged, closed }
public enum PullRequestChecks: String, Equatable, Decodable, Sendable { case passing, failing, pending }

/// The pull request of the branch a session works on.
public struct SessionPullRequest: Equatable, Decodable, Sendable {
    public var number: Int
    public var url: String
    public var state: PullRequestState
    public var checks: PullRequestChecks?

    public init(number: Int, url: String, state: PullRequestState, checks: PullRequestChecks? = nil) { (self.number, self.url, self.state, self.checks) = (number, url, state, checks) }
}

extension SessionPullRequest {
    /// How its chip is tinted: green while it is open (and its checks are not failing), red when its checks fail, purple once merged, quiet
    /// for a draft or a closed one.
    public enum Tone: Equatable { case open, failing, merged, quiet }

    public var tone: Tone {
        switch state {
        case .merged: .merged
        case .closed, .draft: .quiet
        case .open: checks == .failing ? .failing : .open
        }
    }

    /// What its chip says: "#983 · Draft", "#412 · ✓", "#979 · CI ✕", "#412 · CI running", "#88 · Merged"; the number alone while it is open and has no checks.
    public func chipText(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch state {
        case .merged: Copy.sessionPrMerged(number: String(number), bundle: bundle, locale: locale)
        case .closed: Copy.sessionPrClosed(number: String(number), bundle: bundle, locale: locale)
        case .draft: Copy.sessionPrDraft(number: String(number), bundle: bundle, locale: locale)
        case .open:
            switch checks {
            case .passing?: Copy.sessionPrPassing(number: String(number), bundle: bundle, locale: locale)
            case .failing?: Copy.sessionPrFailing(number: String(number), bundle: bundle, locale: locale)
            case .pending?: Copy.sessionPrPending(number: String(number), bundle: bundle, locale: locale)
            case nil: "#\(number)"
            }
        }
    }

    /// For VoiceOver: "Pull request 412, open, checks passing".
    public func spoken(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        let kind: Copy.SessionPrSpoken = switch state {
        case .open: .open
        case .draft: .draft
        case .merged: .merged
        case .closed: .closed
        }
        let checks: String? = switch checks {
        case .passing?: Copy.sessionPrChecksPassing(bundle: bundle, locale: locale)
        case .failing?: Copy.sessionPrChecksFailing(bundle: bundle, locale: locale)
        case .pending?: Copy.sessionPrChecksPending(bundle: bundle, locale: locale)
        case nil: nil
        }
        return [Copy.sessionPrSpoken(state: kind, number: String(number), bundle: bundle, locale: locale), checks].compactMap { $0 }.joined(separator: ", ")
    }
}
