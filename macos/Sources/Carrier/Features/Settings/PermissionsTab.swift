import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// The Permissions page of Settings: the three things macOS has to allow for Carrier (the microphone, Accessibility and notifications), each with what macOS says now and
/// the way to change it, in one place. Dictation and Notifications keep only a notice with a link here while one of them is in the way.
struct PermissionsTabView: View {
    @ObservedObject private var status = PermissionsStatus.shared
    private let page = notificationsPage()

    static let notificationsSettingsURL = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension")!

    var body: some View {
        SettingsPageBody {
            SettingsGroup(id: "macos-permissions", title: Copy.permissionsGroup(), footer: Copy.permissionsFooter()) {
                SettingsTabRow(id: "microphone", title: Copy.dictationItemMicrophone(), detail: Copy.permissionsMicrophoneDetail(), first: true) {
                    HStack(spacing: Tokens.Space.s8) {
                        microphoneChip
                        Button { MicrophoneAccess.openSystemSettings() } label: { Label(Copy.dictationOpenSystemSettings(), icon: .settings) }
                    }
                }
                SettingsTabRow(id: "accessibility", title: Copy.dictationItemAccessibility(), detail: Copy.permissionsAccessibilityDetail()) {
                    HStack(spacing: Tokens.Space.s8) {
                        StatusChip(text: status.accessibilityTrusted ? Copy.dictationStateAllowed() : Copy.dictationStateNotAllowed(), tint: status.accessibilityTrusted ? .green : .orange)
                        Button { FocusedField.openSettings() } label: { Label(Copy.dictationOpenSystemSettings(), icon: .settings) }
                        if status.accessibilityTrusted == false {
                            Button { FocusedField.resetPermission() } label: { Label(Copy.dictationReset(), icon: .refresh) }.help(Copy.dictationResetHelp())
                        }
                    }
                }
                SettingsTabRow(id: "notifications", title: Copy.settingsPageNotifications(), detail: Copy.permissionsNotificationsDetail()) {
                    HStack(spacing: Tokens.Space.s8) {
                        StatusChip(text: status.notifications?.text() ?? page.checking, tint: notificationsTint)
                        if status.notifications != .noBundle {
                            Button { NSWorkspace.shared.open(Self.notificationsSettingsURL) } label: { Label(page.openSystemSettings, icon: .settings) }
                        }
                        if status.notifications == .notAsked {
                            // the first notification is what asks macOS
                            Button { SystemNotificationCentre.shared.sendTest() } label: { Label(page.allow, icon: .check) }.buttonStyle(PrimaryCapsuleButtonStyle())
                        }
                    }
                }
            }
        }
        .buttonStyle(SecondaryCapsuleButtonStyle()).controlSize(.small)
        .task { status.refresh() }
        // back from System Settings, where the person may have changed the answer
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in status.refresh() }
    }

    @ViewBuilder private var microphoneChip: some View {
        switch status.microphone {
        case .allowed: StatusChip(text: Copy.dictationStateAllowed(), tint: .green)
        case .denied: StatusChip(text: Copy.dictationStateNotAllowed(), tint: .orange)
        case .notAsked: StatusChip(text: Copy.permissionsNotAsked(), tint: .secondary)
        }
    }

    private var notificationsTint: Color {
        switch status.notifications {
        case .allowed?: .green
        case .denied?: .orange
        default: .secondary
        }
    }
}

/// What Dictation and Notifications say while a permission is in the way: what it costs and a button to the Permissions page, where it is changed. `detail` is the cost.
struct PermissionNotice: View {
    let title: String
    let detail: String
    let open: () -> Void

    var body: some View {
        SettingsGroup(title: "") {
            SettingsTabRow(title: title, detail: "", first: true, problem: detail) {
                Button(action: open) { Label(Copy.permissionsOpen(), icon: .arrowRight) }.buttonStyle(SecondaryCapsuleButtonStyle()).controlSize(.small)
            }
        }
    }
}
