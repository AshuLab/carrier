import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// The last step: the permissions macOS asks the person for. Those of Carrier (the microphone, Accessibility, notifications) do what Settings > Permissions does, and those of the agents
/// Carrier starts (Full Disk Access, Screen & System Audio Recording) only open their pane of System Settings. All optional; what macOS says is read when the step opens, after a
/// button and each time Carrier comes back to the front.
struct OnboardingPermissionsStep: View {
    let back: () -> Void
    let next: () -> Void
    @ObservedObject private var status = PermissionsStatus.shared

    var body: some View {
        VStack(spacing: Tokens.Space.none) {
            OnboardingIcon(size: 56).onboardingRise(0)
            OnboardingHeading(title: Copy.onboardingPermissionsTitle(), lead: Copy.onboardingPermissionsLead())
                .padding(.top, Tokens.Space.s16).onboardingRise(1)
            VStack(spacing: Tokens.Space.s14) {
                SettingsGroup(title: Copy.onboardingPermissionsGroupCarrier()) {
                    permission(.microphone, Copy.dictationItemMicrophone(), .microphone, onboardingOffer(microphone: status.microphone), first: true, ask: { askMicrophone() }, open: {
                        MicrophoneAccess.openSystemSettings()
                    })
                    // macOS has no "not asked yet" for it, so there is nothing to ask: the row is Allowed or opens System Settings
                    permission(.accessibility, Copy.dictationItemAccessibility(), .user, onboardingOffer(accessibilityTrusted: status.accessibilityTrusted), open: {
                        FocusedField.openSettings()
                    })
                    permission(.notifications, Copy.settingsPageNotifications(), .bell, onboardingOffer(notifications: status.notifications), ask: {
                        SystemNotificationCentre.shared.sendTest()
                        refreshSoon()
                    }, open: {
                        NSWorkspace.shared.open(PermissionsTabView.notificationsSettingsURL)
                    })
                }
                SettingsGroup(title: Copy.onboardingPermissionsGroupAgents()) {
                    agentPermission(.fullDiskAccess, Copy.permissionsFullDiskAccess(), .harddrive, status.fullDiskAccess, first: true)
                    agentPermission(.screenRecording, Copy.permissionsScreenRecording(), .desktop, status.screenRecording)
                }
            }
            .padding(.top, Tokens.Space.s16).onboardingRise(2)
            OnboardingNav(title: Copy.onboardingStart(), back: back, next: next).padding(.top, Tokens.Space.s22).onboardingRise(3)
        }
        .buttonStyle(CarrierButtonStyle())
        .task { status.refresh() }
        // back from System Settings, where the person may have changed the answer
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in status.refresh() }
    }

    private func permission(
        _ which: Copy.OnboardingPermissionDetail, _ title: String, _ icon: AppIcon, _ offer: OnboardingPermissionOffer, first: Bool = false,
        ask: (() -> Void)? = nil, open: @escaping () -> Void
    ) -> some View {
        OnboardingPermissionRow(
            title: title, detail: Copy.onboardingPermissionDetail(which: which), icon: icon, offer: offer, first: first, ask: ask,
            open: {
                open()
                refreshSoon()
            })
    }

    private func agentPermission(_ which: Copy.OnboardingPermissionDetail, _ title: String, _ icon: AppIcon, _ answer: AgentPermission, first: Bool = false) -> some View {
        let kind: AgentPermissionKind = which == .fullDiskAccess ? .fullDiskAccess : .screenRecording
        return permission(which, title, icon, onboardingOffer(agent: answer), first: first, open: {
            NSWorkspace.shared.open(kind.settingsURL)
        })
    }

    private func askMicrophone() {
        Task {
            await DictationController.shared.requestMicrophone()
            status.refresh()
        }
    }

    /// What macOS says may take a moment to change after the button: once now, and once more when it has had time.
    private func refreshSoon() {
        status.refresh()
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            status.refresh()
        }
    }
}

/// One permission: its icon, its name with a small arrow that says it leads to System Settings, one line of what it is for, and at the right the way to allow it, or that it is allowed.
private struct OnboardingPermissionRow: View {
    let title: String
    let detail: String
    let icon: AppIcon
    let offer: OnboardingPermissionOffer
    let first: Bool
    /// Only the permissions that can still be asked for have it.
    let ask: (() -> Void)?
    let open: () -> Void

    var body: some View {
        HStack(spacing: Tokens.Space.s12) {
            OnboardingTile { Glyph(icon, size: 17) }
            VStack(alignment: .leading, spacing: Tokens.Space.s1) {
                HStack(spacing: Tokens.Space.s3) {
                    Text(title).fontWeight(.medium)
                    Glyph(.arrowUpRight, size: 10).foregroundStyle(.tertiary)
                }
                Text(detail).scaledFont(11).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer(minLength: Tokens.Space.s8)
            control
        }
        .padding(.vertical, Tokens.Space.s10).frame(minHeight: 46)
        .overlay(alignment: .top) { if first == false { SettingsDivider() } }
    }

    @ViewBuilder private var control: some View {
        switch offer {
        case .allowed: Badge(Copy.dictationStateAllowed(), tone: .success).lineLimit(1).fixedSize()
        case .ask:
            if let ask { Button(action: ask) { Text(Copy.notificationsAllow()) }.accessibilityLabel("\(Copy.notificationsAllow()), \(title)") }
        case .openSettings:
            Button(action: open) { Text(Copy.dictationOpenSystemSettings()) }.accessibilityLabel("\(Copy.dictationOpenSystemSettings()), \(title)")
        case .checking: ProgressView().controlSize(.small).accessibilityLabel(Copy.pieceChecking())
        case .nothing: EmptyView()
        }
    }
}
