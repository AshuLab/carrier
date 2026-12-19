import Foundation

/// The three things macOS has to allow for Carrier, in the order the Permissions page lists them.
public enum PermissionKind: CaseIterable, Sendable { case microphone, accessibility, notifications }

/// What the Permissions page and its badge in the sidebar count: a permission that is in the way of something the person turned on. A microphone that is blocked
/// matters while Dictation is on, Accessibility while Dictate in any app is on (without it the text goes on the clipboard), and notifications that macOS denied
/// always, since Carrier is how a person finds out an epic needs them. A permission that has not been asked yet, or that this build cannot ask (no bundle), is not in the way:
/// the first dictation or the first notification asks. `notifications` is nil until macOS has answered.
public func permissionsNeedingAttention(
    microphone: MicrophonePermission, dictationOn: Bool, accessibilityTrusted: Bool, globalDictationOn: Bool, notifications: NotificationPermission?
) -> [PermissionKind] {
    var found: [PermissionKind] = []
    if dictationOn, microphone == .denied { found.append(.microphone) }
    if dictationOn, globalDictationOn, accessibilityTrusted == false { found.append(.accessibility) }
    if notifications == .denied { found.append(.notifications) }
    return found
}

/// What every permission of the Permissions page answers in the same words, whatever macOS calls it: allowed, not allowed, not asked yet, or not available from this build.
public enum PermissionAnswer: Equatable, Sendable {
    case allowed, notAllowed, notAsked, unavailable

    public func text(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .allowed: Copy.dictationStateAllowed(bundle: bundle, locale: locale)
        case .notAllowed: Copy.dictationStateNotAllowed(bundle: bundle, locale: locale)
        case .notAsked: Copy.permissionsNotAsked(bundle: bundle, locale: locale)
        case .unavailable: Copy.notificationsNoBundle(bundle: bundle, locale: locale)
        }
    }

    /// Accessibility is allowed or not; macOS has no "not asked yet" for it.
    public init(accessibilityTrusted: Bool) { self = accessibilityTrusted ? .allowed : .notAllowed }
}

extension MicrophonePermission {
    public var answer: PermissionAnswer {
        switch self {
        case .allowed: .allowed
        case .denied: .notAllowed
        case .notAsked: .notAsked
        }
    }
}

extension AgentPermission {
    /// The chip of the Permissions page; nil when the probe could not tell, which is no chip and not a guess.
    public var answer: PermissionAnswer? {
        switch self {
        case .allowed: .allowed
        case .notAllowed: .notAllowed
        case .unknown: nil
        }
    }
}
