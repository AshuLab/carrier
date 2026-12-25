import Foundation

/// A page of Settings: its raw value is its identifier (what an anchor and the remembered page are made of, never shown), and it carries its
/// title, its group and its row of the sidebar. The sidebar is built from these, in the order of the cases.
public enum SettingsPage: String, CaseIterable, Sendable {
    case server, servers
    case providers, sessions, projects
    case watching, roles, identities, behavior
    case general, appearance, notifications, keybindings, audio, dictation, calls, keepAwake = "keep-awake"
    case chat, sidebar, terminal
    case permissions, about

    /// The page for what was stored as the last page: its identifier, or the English title an earlier build stored; General for anything else.
    public init(stored value: String) {
        let english = Copy.bundle("en"), locale = Locale(identifier: "en_US")
        self = Self(rawValue: value) ?? Self.allCases.first { $0.title(bundle: english, locale: locale) == value } ?? .general
    }

    /// The page's name, as the sidebar, the results of a search and the window's title show it.
    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .server: Copy.settingsPageServer(bundle: bundle, locale: locale)
        case .general: Copy.settingsPageGeneral(bundle: bundle, locale: locale)
        case .providers: Copy.settingsPageProviders(bundle: bundle, locale: locale)
        case .appearance: Copy.settingsPageAppearance(bundle: bundle, locale: locale)
        case .notifications: Copy.settingsPageNotifications(bundle: bundle, locale: locale)
        case .keybindings: Copy.settingsPageKeybindings(bundle: bundle, locale: locale)
        case .dictation: Copy.settingsPageDictation(bundle: bundle, locale: locale)
        case .audio: Copy.settingsPageAudio(bundle: bundle, locale: locale)
        case .calls: Copy.settingsPageCalls(bundle: bundle, locale: locale)
        case .keepAwake: Copy.settingsPageKeepAwake(bundle: bundle, locale: locale)
        case .chat: Copy.settingsPageChat(bundle: bundle, locale: locale)
        case .sessions: Copy.settingsPageSessions(bundle: bundle, locale: locale)
        case .projects: Copy.settingsPageProjects(bundle: bundle, locale: locale)
        case .sidebar: Copy.settingsPageSidebar(bundle: bundle, locale: locale)
        case .terminal: Copy.settingsPageTerminal(bundle: bundle, locale: locale)
        case .roles: Copy.settingsPageRoles(bundle: bundle, locale: locale)
        case .identities: Copy.settingsPageIdentities(bundle: bundle, locale: locale)
        case .watching: Copy.settingsPageWatching(bundle: bundle, locale: locale)
        case .behavior: Copy.settingsPageBehavior(bundle: bundle, locale: locale)
        case .servers: Copy.settingsPageServers(bundle: bundle, locale: locale)
        case .permissions: Copy.settingsPagePermissions(bundle: bundle, locale: locale)
        case .about: Copy.settingsPageAbout(bundle: bundle, locale: locale)
        }
    }

    /// A group of the sidebar, in its order. The first four are the server's side: the Server tile alone, bigger than the rest since nothing else in the app
    /// works without it; Remote Hosts under it, the app's own list of the server's other hosts; and Work and Fleet, the pages of This Mac's server.
    /// A divider follows, and the rest are this app's side (ADR 0080). A group with no heading is the page or pages alone.
    public enum Group: CaseIterable, Sendable {
        case server, hosts, work, fleet, app, workspace, system

        public func heading(bundle: Bundle? = nil, locale: Locale = .current) -> String? {
            switch self {
            case .server, .hosts, .app: nil
            case .work: Copy.settingsGroupWork(bundle: bundle, locale: locale)
            case .fleet: Copy.settingsGroupFleet(bundle: bundle, locale: locale)
            case .workspace: Copy.settingsGroupWorkspace(bundle: bundle, locale: locale)
            case .system: Copy.settingsGroupSystem(bundle: bundle, locale: locale)
            }
        }

        /// The group is above the sidebar's divider: the server's side, This Mac's server and the hosts, and not this app's.
        public var isServerSide: Bool {
            switch self {
            case .server, .hosts, .work, .fleet: true
            case .app, .workspace, .system: false
            }
        }
    }

    public var group: Group {
        switch self {
        case .server: .server
        case .servers: .hosts
        case .providers, .sessions, .projects: .work
        case .watching, .roles, .identities, .behavior: .fleet
        case .general, .appearance, .notifications, .keybindings, .audio, .dictation, .calls, .keepAwake: .app
        case .chat, .sidebar, .terminal: .workspace
        case .permissions, .about: .system
        }
    }

    /// The page is a native `Form` of grouped sections. The other (the projects) is a list of its own, which a form
    /// would not hold.
    public var usesForm: Bool {
        switch self {
        case .server, .providers, .sessions, .roles, .identities, .watching, .behavior, .general, .appearance, .notifications, .keybindings, .audio, .dictation, .calls, .keepAwake, .chat, .sidebar, .terminal, .servers, .permissions, .about: true
        case .projects: false
        }
    }

    /// The page's icon in the sidebar.
    public var icon: AppIcon {
        switch self {
        case .server: .server
        case .general: .settings
        case .notifications: .bell
        case .appearance: .brush
        case .terminal: .terminal
        case .sidebar: .sidebar
        case .chat: .messages
        case .dictation: .microphone
        case .keybindings: .keyboard
        case .audio: .waveform
        case .calls: .call
        case .keepAwake: .cup
        case .about: .info
        case .providers: .brain
        case .servers: .server
        case .behavior: .sliders
        case .watching: .inbox
        case .roles: .users
        case .identities: .user
        case .sessions: .history
        case .projects: .folder
        case .permissions: .lock
        }
    }

    /// The line under the title.
    public func detail(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .server: Copy.settingsPageServerDetail(bundle: bundle, locale: locale)
        case .general: Copy.settingsPageGeneralDetail(bundle: bundle, locale: locale)
        case .providers: Copy.settingsPageProvidersDetail(bundle: bundle, locale: locale)
        case .appearance: Copy.settingsPageAppearanceDetail(bundle: bundle, locale: locale)
        case .notifications: Copy.settingsPageNotificationsDetail(bundle: bundle, locale: locale)
        case .keybindings: Copy.settingsPageKeybindingsDetail(bundle: bundle, locale: locale)
        case .dictation: Copy.settingsPageDictationDetail(bundle: bundle, locale: locale)
        case .audio: Copy.settingsPageAudioDetail(bundle: bundle, locale: locale)
        case .calls: Copy.settingsPageCallsDetail(bundle: bundle, locale: locale)
        case .keepAwake: Copy.settingsPageKeepAwakeDetail(bundle: bundle, locale: locale)
        case .chat: Copy.settingsPageChatDetail(bundle: bundle, locale: locale)
        case .sessions: Copy.settingsPageSessionsDetail(bundle: bundle, locale: locale)
        case .projects: Copy.settingsPageProjectsDetail(bundle: bundle, locale: locale)
        case .sidebar: Copy.settingsPageSidebarDetail(bundle: bundle, locale: locale)
        case .terminal: Copy.settingsPageTerminalDetail(bundle: bundle, locale: locale)
        case .roles: Copy.settingsPageRolesDetail(bundle: bundle, locale: locale)
        case .identities: Copy.settingsPageIdentitiesDetail(bundle: bundle, locale: locale)
        case .watching: Copy.settingsPageWatchingDetail(bundle: bundle, locale: locale)
        case .behavior: Copy.settingsPageBehaviorDetail(bundle: bundle, locale: locale)
        case .servers: Copy.settingsPageServersDetail(bundle: bundle, locale: locale)
        case .permissions: Copy.settingsPagePermissionsDetail(bundle: bundle, locale: locale)
        case .about: Copy.settingsPageAboutDetail(bundle: bundle, locale: locale)
        }
    }

    /// The pages a person can find, in the sidebar, the search and the palette. shortcut: Calls is a prototype and only the development build lists it, with Audio, which it shares with Dictation; take the filter out when it ships.
    public static let listed = listed(devBuild: isDevBuild)
    static func listed(devBuild: Bool) -> [SettingsPage] { allCases.filter { [.calls, .audio].contains($0) == false || devBuild } }
    public static func pages(in group: Group) -> [SettingsPage] { listed.filter { $0.group == group } }
}
