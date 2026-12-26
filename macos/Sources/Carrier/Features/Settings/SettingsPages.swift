import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

// The detail of the Settings window: the chosen page in a scroll of its own.

/// How wide the pages of rows are, whatever the window: the same for every page.
let settingsColumnWidth: CGFloat = 760

/// The chosen page in a scroll of its own; its title is the window's toolbar. The readiness banner shows over every page while something is
/// missing or being looked for.
struct SettingsPages: View {
    let state: ConnectionState?
    let canReload: Bool
    var sessions: [SessionRow] = []
    let navigator: SettingsNavigator
    /// The place the search chose: scrolled to and shown for a moment, once the page is drawn.
    @Binding var target: SettingsEntry?
    @Binding var headerNote: SettingsHeaderNote?
    /// What a screen of a page says of itself in the toolbar (a provider's name, an account's), when it is not the page's.
    @Binding var title: SettingsTitle?
    @ObservedObject var setup: SetupController = .shared
    @State private var highlight: String?
    /// What the page keeps at the foot of the window.
    @State private var foot: SettingsFoot?
    /// The width the page has, to center the column in it.
    @State private var width: CGFloat = 0
    private var page: SettingsPage { navigator.page }
    private var inset: CGFloat { max(0, (width - settingsColumnWidth) / 2) }

    var body: some View {
        ScrollViewReader { proxy in
            Group {
                if page.usesForm {
                    // the form scrolls by itself; what is said over every page of its own kind stays above it
                    VStack(spacing: Tokens.Space.none) {
                        notices.padding(.horizontal, Tokens.Space.s24 + inset).padding(.top, showsNotices ? Tokens.Space.s24 : Tokens.Space.none).padding(.bottom, showsNotices ? Tokens.Space.s8 : Tokens.Space.none)
                        pageContent
                    }
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: Tokens.Space.s14) {
                            notices
                            pageContent
                        }
                        .padding(Tokens.Space.s24).frame(maxWidth: .infinity, alignment: .topLeading)
                    }
                }
            }
            // the page is centered by margins of its scroll view, not by narrowing the view: the scroll bar stays at the edge of the
            // window and what scrolls under the toolbar reaches both sides of it
            .contentMargins(.horizontal, inset, for: .scrollContent)
            .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { width = $0 }
            .environment(\.settingsForm, page.usesForm)
            .safeAreaInset(edge: .bottom, spacing: Tokens.Space.none) { if let foot { foot.view.id(foot.id) } }
            // the theme's color under the page, as under the main window's views
            .themedWindowBackground()
            .id(page)
            // the page is drawn a moment after it is chosen: scroll to the place, show it, and let it go
            .task(id: target?.id) {
                guard let place = target, place.page == page else { return }
                try? await Task.sleep(for: .milliseconds(200))
                withAnimation { proxy.scrollTo(place.anchor, anchor: .center) }
                highlight = place.anchor
                try? await Task.sleep(for: .seconds(1.8))
                highlight = nil
                target = nil
            }
        }
        .environment(\.settingsPage, page)
        .environment(\.settingsHighlight, highlight)
        .environment(\.settingsTargetRow, target.flatMap { $0.page == page ? $0.rowID : nil })
        .onPreferenceChange(SettingsHeaderNoteKey.self) { headerNote = $0 }
        .onPreferenceChange(SettingsTitleKey.self) { title = $0 }
        .onPreferenceChange(SettingsFootKey.self) { foot = $0 }
    }

    /// The readiness banner and what detecting said belong to the pages where it is fixed, not to every page.
    private var showsReadiness: Bool { page == .server && (banner.state != .ready || setup.message != nil) }
    /// An older host left running because a session is working is said on every page: what it cannot answer is refused with the same words.
    private var restartNotice: SessionsHostNotice? { settingsRestartNotice(restartAdvised: SessionsHostStarter.shared.restartAdvised) }
    private var showsNotices: Bool { restartNotice != nil || showsReadiness }
    private var banner: ReadinessBanner { readinessBanner(missing: setup.missing, detecting: setup.detecting) }

    @ViewBuilder private var notices: some View {
        if showsNotices {
            VStack(alignment: .leading, spacing: Tokens.Space.s8) {
                if let restartNotice {
                    ProblemNotice(title: restartNotice.title, detail: restartNotice.line, symbol: .refresh)
                }
                if showsReadiness {
                    if banner.state != .ready {
                        ReadinessBannerView(banner: banner, detecting: setup.detecting) { setup.detect() }
                    }
                    if let message = setup.message {
                        Label(message, icon: .warningFilled).scaledFont(12).foregroundStyle(.orange)
                    }
                }
            }
        }
    }

    @ViewBuilder private var pageContent: some View {
        // the pages of the Fleet group change `engine.json`: with none there is nothing to change, and the setup is what makes it
        if page.group == .fleet, FleetModel.shared.state(state) == .notSet {
            FleetNotSetUpView()
        } else {
            pageBody
        }
    }

    @ViewBuilder private var pageBody: some View {
        switch page {
        case .server: ServerTabView(place: navigator.place, go: navigator.go, setup: setup)
        case .general: GeneralTabView()
        case .appearance: AppearanceTabView()
        case .terminal: TerminalTabView(place: navigator.place, go: navigator.go)
        case .sidebar: SidebarTabView()
        case .chat: ChatTabView()
        case .dictation: DictationTabView(place: navigator.place, go: navigator.go)
        case .keybindings: KeybindingsTabView()
        case .audio: AudioTabView()
        case .calls: CallsTabView(place: navigator.place, go: navigator.go)
        case .keepAwake: KeepAwakeTabView()
        case .about: AboutTabView(updater: AppUpdater.shared)
        case .providers: ProvidersTabView(place: navigator.place, go: navigator.go, back: navigator.back, openRoles: { navigator.go(.roles) })
        case .servers: ServersTabView()
        case .behavior: BehaviorTabView(go: navigator.go)
        case .watching: WatchingTabView(place: navigator.place, go: navigator.go, state: state, canReload: canReload, openRoles: { navigator.go(.roles) })
        case .roles: RolesTabView(place: navigator.place, go: navigator.go, state: state)
        case .identities: IdentitiesTabView(place: navigator.place, go: navigator.go)
        case .sessions: SessionsTabView()
        case .projects: ProjectsTabView(place: navigator.place, go: navigator.go, sessions: sessions, state: state)
        case .notifications: NotificationsTabView(centre: SystemNotificationCentre.shared, reader: SystemNotificationCentre.shared, openPermissions: { navigator.go(.permissions) })
        case .permissions: PermissionsTabView()
        }
    }
}
