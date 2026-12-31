import CarrierCore
import CarrierUI

/// The app's places, and `action`, its round button, which is never selected. An iPhone's bar has Sessions, Fleet and Projects, and the other two are in its side menu; on a wide screen the sidebar's foot has them all.
enum PhoneTab: String, CaseIterable, Identifiable {
    case sessions, fleet, projects, servers, settings, action

    var id: String { rawValue }

    var icon: AppIcon {
        switch self {
        case .sessions: .messages
        case .fleet: .send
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
        case .fleet: Copy.fleetName()
        case .projects: Copy.phoneProjectsTitle()
        case .servers: Copy.phoneServersLabel()
        case .settings: Copy.phoneSettingsTitle()
        case .action: Copy.phoneNewSessionTitle()
        }
    }
}
