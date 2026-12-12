import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// The Permissions page of Settings: the three things macOS has to allow for Carrier (the microphone, Accessibility and notifications) and, in a group of their own, the two that are for its agents (Full Disk Access, Screen & System Audio Recording), each with what macOS says now and
/// the way to change it, in one place. Dictation and Notifications keep only a notice with a link here while one of them is in the way.
struct PermissionsTabView: View {
    @ObservedObject private var status = PermissionsStatus.shared
    private let page = notificationsPage()

    static let notificationsSettingsURL = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension")!

    var body: some View {
        SettingsPageBody {
            SettingsGroup(id: "macos-permissions", title: Copy.permissionsGroup(), footer: Copy.permissionsFooter()) {
                // each row: its state, then what changes it, with Open System Settings always last so it ends every row in the same place; none of it wraps, the text on the left gives way
                SettingsTabRow(id: "microphone", title: Copy.dictationItemMicrophone(), detail: Copy.permissionsMicrophoneDetail(), first: true) {
                    HStack(spacing: Tokens.Space.s8) {
                        PermissionChip(answer: status.microphone.answer)
                        openButton { MicrophoneAccess.openSystemSettings() }
                    }
                    .fixedSize()
                }
                SettingsTabRow(id: "accessibility", title: Copy.dictationItemAccessibility(), detail: Copy.permissionsAccessibilityDetail()) {
                    HStack(spacing: Tokens.Space.s8) {
                        PermissionChip(answer: PermissionAnswer(accessibilityTrusted: status.accessibilityTrusted))
                        if status.accessibilityTrusted == false {
                            Button { FocusedField.resetPermission() } label: { Text(Copy.dictationReset()) }.help(Copy.dictationResetHelp())
                        }
                        openButton { FocusedField.openSettings() }
                    }
                    .fixedSize()
                }
                // how macOS shows them (Banners · sound on) is the row's own line: the answer above it is the same as the others'
                SettingsTabRow(
                    id: "notifications", title: Copy.settingsPageNotifications(), detail: Copy.permissionsNotificationsDetail(), note: delivery?.text,
                    problem: delivery?.nothingShows == true ? delivery?.text : nil
                ) {
                    HStack(spacing: Tokens.Space.s8) {
                        PermissionChip(answer: status.notifications?.answer ?? .notAsked, checking: status.notifications == nil)
                        if status.notifications == .notAsked {
                            // the first notification is what asks macOS
                            Button { SystemNotificationCentre.shared.sendTest() } label: { Text(page.allow) }.buttonStyle(PrimaryCapsuleButtonStyle())
                        }
                        if status.notifications != .noBundle { openButton { NSWorkspace.shared.open(Self.notificationsSettingsURL) } }
                    }
                    .fixedSize()
                }
            }
            // for the agents Carrier starts, not for Carrier: nothing here is ever in the way of Carrier itself, so they are never an attention in the sidebar
            SettingsGroup(id: "agent-permissions", title: Copy.onboardingPermissionsGroupAgents()) {
                row(id: "full-disk-access", title: Copy.permissionsFullDiskAccess(), detail: Copy.onboardingPermissionDetail(which: .fullDiskAccess), permission: status.fullDiskAccess, kind: .fullDiskAccess, first: true)
                row(id: "screen-recording", title: Copy.permissionsScreenRecording(), detail: Copy.onboardingPermissionDetail(which: .screenRecording), permission: status.screenRecording, kind: .screenRecording)
            }
        }
        .buttonStyle(SecondaryCapsuleButtonStyle())
        .task { status.refresh() }
        // back from System Settings, where the person may have changed the answer
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in status.refresh() }
    }

    /// A permission for the agents: its answer when the probe could tell, and the way to its pane of System Settings.
    private func row(id: String, title: String, detail: String, permission: AgentPermission, kind: AgentPermissionKind, first: Bool = false) -> some View {
        SettingsTabRow(id: id, title: title, detail: detail, first: first) {
            HStack(spacing: Tokens.Space.s8) {
                if let answer = permission.answer { PermissionChip(answer: answer) }
                openButton { NSWorkspace.shared.open(kind.settingsURL) }
            }
            .fixedSize()
        }
    }

    private func openButton(_ action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(Copy.dictationOpenSystemSettings()) }
    }

    /// What macOS says of how notifications show, while they are allowed.
    private var delivery: (text: String, nothingShows: Bool)? {
        status.notifications?.deliveryText().map { ($0, status.notifications?.showsNothing == true) }
    }
}

/// The answer of a permission as a chip, the same three words and colors for each: Allowed in green, Not allowed in orange, Not asked yet in grey. One line, never wrapped.
struct PermissionChip: View {
    let answer: PermissionAnswer
    /// macOS has not answered yet
    var checking = false

    var body: some View {
        StatusChip(text: checking ? notificationsPage().checking : answer.text(), tint: checking ? .secondary : tint).lineLimit(1)
    }

    private var tint: Color {
        switch answer {
        case .allowed: .green
        case .notAllowed: .orange
        case .notAsked, .unavailable: .secondary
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
                Button(action: open) { Text(Copy.permissionsOpen()) }.buttonStyle(SecondaryCapsuleButtonStyle())
            }
        }
    }
}
