import Foundation

/// Why a host's projects could not be read, as a kind the view tells apart (never by the words) and the words the host or the app said. The sheet that chooses where to work draws
/// one card for each host that has it (`HostProblemCard`): the kind says the icon, the title, the sentence and the button; `text` is the long message the other screens still show.
public struct HostReadProblem: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        /// The host is running a sessions service older than the app: it lacks `listProjects` or `hostInfo`.
        case needsNewerHost
        /// The host did not answer (its connection is down or closed).
        case notAnswering
        /// The host answered with a refusal of its own.
        case refused
    }

    public let kind: Kind
    /// The long words: the app's message for an older host or one that does not answer, the host's own for a refusal.
    public let text: String

    public init(kind: Kind, text: String) { (self.kind, self.text) = (kind, text) }

    /// What a failed `listProjects` or `hostInfo` of a host says: older than the app, a refusal in the host's words, or no answer (any error that is not a refusal).
    public static func reading(_ error: Error, bundle: Bundle? = nil, locale: Locale = .current) -> HostReadProblem {
        if case ControlError.remote(let refusal) = error {
            if refusal.isHostLacking("listProjects") || refusal.isHostLacking("hostInfo") {
                return HostReadProblem(kind: .needsNewerHost, text: Refusal.projectsNeedNewerHost.shown(bundle: bundle, locale: locale))
            }
            if refusal.has(Refusal.hostNotAnswering.code ?? "") {
                return HostReadProblem(kind: .notAnswering, text: refusal.shown(bundle: bundle, locale: locale))
            }
            return HostReadProblem(kind: .refused, text: refusal.shown(bundle: bundle, locale: locale))
        }
        return HostReadProblem(kind: .notAnswering, text: Refusal.hostNotAnswering.shown(bundle: bundle, locale: locale))
    }

    /// A host the host menu already says cannot be reached (its row's `tone` is `.bad`): `detail` is the reason that row gives, and it is not asked.
    public static func unreachable(detail: String) -> HostReadProblem { HostReadProblem(kind: .notAnswering, text: detail) }

    /// The symbol of the card's tile: an arrow up for a host to update, a plug for one that does not answer, a warning for anything else.
    public var icon: AppIcon {
        switch kind {
        case .needsNewerHost: .arrowUp
        case .notAnswering: .plug
        case .refused: .warning
        }
    }

    /// The card's short title.
    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch kind {
        case .needsNewerHost: Copy.projectsHostProblemNeedsNewerTitle(bundle: bundle, locale: locale)
        case .notAnswering: Copy.projectsHostProblemUnreachableTitle(bundle: bundle, locale: locale)
        case .refused: Copy.projectsHostProblemRefusedTitle(bundle: bundle, locale: locale)
        }
    }

    /// The card's sentence: what to do, naming `host`; for a refusal, the host's own words.
    public func line(host: String, bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch kind {
        case .needsNewerHost: Copy.projectsHostProblemNeedsNewerLine(host: host, bundle: bundle, locale: locale)
        case .notAnswering: Copy.projectsHostProblemUnreachableLine(host: host, bundle: bundle, locale: locale)
        case .refused: text
        }
    }

    /// The card's button: Reconnect for a host that does not answer, Try again for the rest.
    public func actionTitle(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch kind {
        case .notAnswering: Copy.hostReconnect(bundle: bundle, locale: locale)
        case .needsNewerHost, .refused: Copy.projectsHostProblemTryAgain(bundle: bundle, locale: locale)
        }
    }

    /// Whether the button looks at the host's connection again before the host is read again, as the sidebar's Reconnect does.
    public var reconnects: Bool { kind == .notAnswering }

    /// What VoiceOver says for the button, so that it names the host it acts on.
    public func actionLabel(host: String, bundle: Bundle? = nil, locale: Locale = .current) -> String {
        reconnects
            ? Copy.projectsHostProblemReconnectLabel(host: host, bundle: bundle, locale: locale)
            : Copy.projectsHostProblemTryAgainLabel(host: host, bundle: bundle, locale: locale)
    }
}
