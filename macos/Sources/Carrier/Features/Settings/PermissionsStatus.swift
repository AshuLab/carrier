import AppKit
import CarrierCore
import SwiftUI

/// What macOS says now about the three permissions Carrier asks for (the Permissions page, its badge in the sidebar and the notices on Dictation and Notifications read it).
/// It is asked again each time Carrier comes back to the front, since the person allows them in System Settings.
@MainActor final class PermissionsStatus: ObservableObject {
    static let shared = PermissionsStatus()

    @Published private(set) var microphone: MicrophonePermission
    @Published private(set) var accessibilityTrusted: Bool
    /// nil until macOS has answered
    @Published private(set) var notifications: NotificationPermission?
    private let trust = SystemAccessibilityTrust()

    private init() {
        microphone = DictationController.shared.microphone
        accessibilityTrusted = trust.isTrusted()
    }

    func refresh() {
        microphone = DictationController.shared.microphoneStatus()
        accessibilityTrusted = trust.isTrusted()
        readPermission(bundleIdentifier: Bundle.main.bundleIdentifier, reader: SystemNotificationCentre.shared) { [weak self] in self?.notifications = $0 }
    }

    /// The permissions that are in the way of something the person turned on (`permissionsNeedingAttention`).
    var attention: [PermissionKind] {
        permissionsNeedingAttention(
            microphone: microphone, dictationOn: DictationController.shared.enabled, accessibilityTrusted: accessibilityTrusted,
            globalDictationOn: AppPreferences().dictationGlobal, notifications: notifications)
    }
}
