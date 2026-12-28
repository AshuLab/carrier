import AppKit
import CarrierCore
import SwiftUI

/// What macOS says now about the three permissions Carrier asks for (the Permissions page, its badge in the sidebar and the notices on Dictation and Notifications read it), and about the
/// two that are for the agents (the permissions step of the onboarding); those two are never in `attention`.
/// It is asked again each time Carrier comes back to the front, since the person allows them in System Settings.
@MainActor final class PermissionsStatus: ObservableObject {
    static let shared = PermissionsStatus()

    @Published private(set) var microphone: MicrophonePermission
    @Published private(set) var accessibilityTrusted: Bool
    /// nil until macOS has answered
    @Published private(set) var notifications: NotificationPermission?
    /// For the agents, not Carrier (`AgentPermissionProbes` says how far each answer goes).
    @Published private(set) var fullDiskAccess: AgentPermission
    @Published private(set) var screenRecording: AgentPermission
    private let trust = SystemAccessibilityTrust()

    private init() {
        microphone = DictationController.shared.microphone
        accessibilityTrusted = trust.isTrusted()
        fullDiskAccess = AgentPermissionProbes.fullDiskAccess()
        screenRecording = AgentPermissionProbes.screenRecording()
    }

    func refresh() {
        microphone = DictationController.shared.microphoneStatus()
        accessibilityTrusted = trust.isTrusted()
        fullDiskAccess = AgentPermissionProbes.fullDiskAccess()
        screenRecording = AgentPermissionProbes.screenRecording()
        readPermission(bundleIdentifier: Bundle.main.bundleIdentifier, reader: SystemNotificationCentre.shared) { [weak self] in self?.notifications = $0 }
    }

    /// The permissions that are in the way of something the person turned on (`permissionsNeedingAttention`).
    var attention: [PermissionKind] {
        permissionsNeedingAttention(
            microphone: microphone, dictationOn: DictationController.shared.enabled, accessibilityTrusted: accessibilityTrusted,
            globalDictationOn: AppPreferences().dictationGlobal, notifications: notifications)
    }
}
