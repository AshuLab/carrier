import Foundation

/// What a call can be told from any app.
public enum CallAction: CaseIterable, Sendable {
    case call, mute, hangUp

    /// Call takes its keys while there is no call, and the others only during one: the rest of the time they are the other apps'.
    public func isLive(inCall: Bool) -> Bool { (self == .call) != inCall }

    var preference: PreferenceKey<String> {
        switch self {
        case .call: Preference.callShortcutCall
        case .mute: Preference.callShortcutMute
        case .hangUp: Preference.callShortcutHangUp
        }
    }
}

extension AppPreferences {
    /// The keys of an action; nil when the person cleared them.
    public func callShortcut(_ action: CallAction) -> DictationShortcut? { DictationShortcut(stored: value(action.preference)) }
    public func setCallShortcut(_ action: CallAction, _ shortcut: DictationShortcut?) { store(shortcut?.stored ?? "", for: action.preference) }

    /// Whether the keys are already an action's that is live at the same time as `action` (any action when nil).
    public func callsUse(_ keys: DictationShortcut, besides action: CallAction? = nil) -> Bool {
        CallAction.allCases.contains { other in
            callShortcut(other) == keys && other != action && (action == nil || [true, false].contains { other.isLive(inCall: $0) && action!.isLive(inCall: $0) })
        }
    }
}
