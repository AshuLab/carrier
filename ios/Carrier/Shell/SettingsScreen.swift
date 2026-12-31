import CarrierCore
import CarrierUI
import SwiftUI

/// A page of Settings, and the row of it a search chose.
struct SettingsRoute: Hashable {
    let page: SettingsPage
    var anchor: String?
}

/// Settings, pushed over a tab from the side menu.
struct SettingsHome: Hashable {}

/// Settings on a wide screen, beside the sidebar.
struct SettingsScreen: View {
    let servers: PhoneServers
    /// For the chat of a new session started from here.
    let list: SessionsList
    @Binding var path: NavigationPath

    var body: some View {
        NavigationStack(path: $path) {
            SettingsList(servers: servers).settingsDestinations(servers: servers).chatDestinations(servers: servers, list: list)
        }
        .opensChats($path)
    }
}

extension View {
    /// Settings and its pages, for the root of a stack.
    func settingsDestinations(servers: PhoneServers) -> some View {
        navigationDestination(for: SettingsHome.self) { _ in SettingsList(servers: servers).environment(\.sideMenu, nil).toolbarVisibility(.hidden, for: .tabBar) }
            .navigationDestination(for: SettingsRoute.self) { SettingsPageScreen(route: $0, servers: servers).toolbarVisibility(.hidden, for: .tabBar) }
            .navigationDestination(for: SettingsChoice.self) { SettingsChoiceScreen(choice: $0).toolbarVisibility(.hidden, for: .tabBar) }
            .navigationDestination(for: CodeShowcase.Route.self) { _ in CodeShowcase().toolbarVisibility(.hidden, for: .tabBar) }
            .navigationDestination(for: FeedShowcase.Route.self) { _ in FeedShowcase().toolbarVisibility(.hidden, for: .tabBar) }
    }
}

/// What belongs to this device and not to a server: the Mac's own pages that mean something here, Face ID, a search over their rows, and the app's version.
struct SettingsList: View {
    let servers: PhoneServers
    @Environment(\.shell) private var shell
    @State private var query = ""
    @AppStorage(Preference.appearanceTheme) private var theme

    private var searching: Bool { query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false }

    var body: some View {
        ThemedList {
            if searching {
                results
            } else {
                Section {
                    link(.appearance, .purple, value: theme.title())
                    link(.chat, .blue)
                    link(.sidebar, .orange, icon: .inbox)
                    link(.general, .gray)
                }
                SecurityGroup()
                Section { link(.about, .gray) }
                if servers.fixtureMode {
                    Section {
                        NavigationLink("Showcase (fixture mode)") { Showcase().toolbarVisibility(.hidden, for: .tabBar) }
                        NavigationLink("Code and diffs (fixture mode)", value: CodeShowcase.Route())
                        NavigationLink("The feed's work (fixture mode)", value: FeedShowcase.Route())
                        Button("A call (fixture mode)") { shell.call(nil) }
                    }
                }
                Section {} footer: {
                    Text(AppVersion.line()).scaledFont(12).foregroundStyle(.tertiary).frame(maxWidth: .infinity).padding(.top, Tokens.Space.s8)
                }
            }
        }
        .listStyle(.insetGrouped)
        .screenTitle(Copy.phoneSettingsTitle())
        .searchable(text: $query, placement: .toolbar, prompt: Copy.phoneSettingsSearch())
        .searchMinimized()
    }

    @ViewBuilder private var results: some View {
        let found = settingsResults(query, in: phoneSettingsIndex())
        let security = SecurityGroup.matches(query)
        if security { SecurityGroup() }
        if found.isEmpty == false {
            Section {
                ForEach(found) { entry in
                    NavigationLink(value: SettingsRoute(page: entry.page, anchor: entry.isPage ? nil : entry.anchor)) {
                        VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                            Text(entry.title)
                            if entry.isPage == false { Text(verbatim: "\(phonePageTitle(entry.page)) › \(entry.group)").font(.footnote).foregroundStyle(.secondary) }
                        }
                    }
                }
            }
        } else if security == false {
            ContentUnavailableView.search(text: query).listRowBackground(Color.clear)
        }
    }

    private func link(_ page: SettingsPage, _ color: Color, value: String = "", icon: AppIcon? = nil) -> some View {
        NavigationLink(value: SettingsRoute(page: page)) {
            HStack(spacing: Tokens.Space.s12) {
                SettingsTile(icon: icon ?? page.icon, color: color)
                Text(phonePageTitle(page)).scaledFont(17)
                Spacer()
                Text(value).scaledFont(17).foregroundStyle(.secondary)
            }
        }
    }
}

/// The colored square with a white icon that leads a row of the root.
struct SettingsTile: View {
    let icon: AppIcon
    let color: Color

    var body: some View {
        Glyph(icon, size: 17).foregroundStyle(.white).frame(width: 29, height: 29)
            .background(color, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .accessibilityHidden(true)
    }
}
