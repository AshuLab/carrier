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
