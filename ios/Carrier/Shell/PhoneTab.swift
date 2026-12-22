import CarrierCore
import CarrierUI

/// The app's four tabs, in the order the bar draws them, and `action`, its round button, which is never selected.
enum PhoneTab: String, CaseIterable, Identifiable {
    case sessions, projects, servers, settings, action

    var id: String { rawValue }

    var icon: AppIcon {
        switch self {
        case .sessions: .messages
        case .projects: .folder
        case .servers: .server
        case .settings: .settings
        case .action: .plus
        }
    }

    /// What VoiceOver says of the tab, whose bar draws no words; the system says the badge after it.
    var label: String {
        switch self {
        case .sessions: Copy.phoneSessionsTitle()
        case .projects: Copy.phoneProjectsTitle()
        case .servers: Copy.phoneServersLabel()
        case .settings: Copy.phoneSettingsTitle()
        case .action: Copy.phoneNewSessionTitle()
        }
    }
}
