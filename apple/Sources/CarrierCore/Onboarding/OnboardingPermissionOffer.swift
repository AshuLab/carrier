import Foundation

// What the permissions step of the first-run flow puts at the right of a permission's row, from what macOS says of it: the green "Allowed", a button that asks macOS, a button that opens
// System Settings (where the person allows it), a spinner while macOS has not answered, or nothing. The Permissions page of Settings does the same three for Carrier's own.

public enum OnboardingPermissionOffer: Equatable, Sendable {
    /// macOS has not answered yet.
    case checking
    case allowed
    /// A button that asks macOS now (the microphone, notifications): the first time, macOS shows its own question.
    case ask
    /// A button to the pane of System Settings where the person allows it.
    case openSettings
    /// Nothing can be done from here (notifications of a build that is not an app).
    case nothing
}

public func onboardingOffer(microphone: MicrophonePermission) -> OnboardingPermissionOffer {
    switch microphone {
    case .allowed: .allowed
    case .notAsked: .ask
    case .denied: .openSettings
    }
}

public func onboardingOffer(accessibilityTrusted: Bool) -> OnboardingPermissionOffer { accessibilityTrusted ? .allowed : .openSettings }

public func onboardingOffer(notifications: NotificationPermission?) -> OnboardingPermissionOffer {
    switch notifications {
    case nil: .checking
    case .allowed?: .allowed
    case .notAsked?: .ask
    case .denied?: .openSettings
    case .noBundle?: .nothing
    }
}

/// An agent's permission: not allowed and unknown both show the button, and only the first says nothing more: the probe of Full Disk Access cannot always tell.
public func onboardingOffer(agent: AgentPermission) -> OnboardingPermissionOffer { agent == .allowed ? .allowed : .openSettings }
