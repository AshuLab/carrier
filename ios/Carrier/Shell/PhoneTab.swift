import CarrierCore
import CarrierUI
import Observation
import SwiftUI

/// The app's four tabs, in the order the floating bar draws them.
enum PhoneTab: String, CaseIterable, Identifiable {
    case sessions, projects, servers, settings

    var id: String { rawValue }

    var icon: AppIcon {
        switch self {
        case .sessions: .messages
        case .projects: .folder
        case .servers: .server
        case .settings: .settings
        }
    }

    /// What VoiceOver says of the tab, whose bar draws no words.
    func label(needYou: Int, serverProblem: Bool) -> String {
        switch self {
        case .sessions: needYou > 0 ? Copy.phoneTabSessionsNeedYou(count: needYou) : Copy.phoneSessionsTitle()
        case .projects: Copy.phoneProjectsTitle()
        case .servers: serverProblem ? Copy.phoneTabServersProblem() : Copy.phoneServersLabel()
        case .settings: Copy.phoneSettingsTitle()
        }
    }
}

/// Which tabs show their root page now. The floating bar is for the roots: a pushed page (a chat, Snoozed, a server's page) hides it, and a root tells it by `tabBarRoot`, which is on screen only while no page is pushed over it.
@Observable final class TabBarRoots {
    var shown: Set<PhoneTab> = []
}

extension EnvironmentValues {
    @Entry var tabBarRoots = TabBarRoots()
}

extension View {
    /// Marks this view as the root page of `tab`: the floating tab bar shows while it is on screen and hides while a page is pushed over it.
    func tabBarRoot(_ tab: PhoneTab) -> some View { modifier(TabBarRoot(tab: tab)) }
}

private struct TabBarRoot: ViewModifier {
    let tab: PhoneTab
    @Environment(\.tabBarRoots) private var roots

    func body(content: Content) -> some View {
        content
            .onAppear { roots.shown.insert(tab) }
            .onDisappear { roots.shown.remove(tab) }
    }
}
