import CarrierCore
import CarrierUI
import SwiftUI

/// A page of the Settings tab, and the row of it a search chose.
struct SettingsRoute: Hashable {
    let page: SettingsPage
    var anchor: String?
}

/// The Settings tab: what belongs to this iPhone and not to a server. The Mac's own pages that mean something here, Face ID, and a search over their rows.
struct SettingsScreen: View {
    let servers: PhoneServers
    /// For the chat of a new session started from this tab.
    let list: SessionsList
    @Binding var path: NavigationPath
    @State private var query = ""
    @AppStorage(Preference.appearanceTheme) private var theme

    private var searching: Bool { query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false }

    var body: some View {
        NavigationStack(path: $path) {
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
                }
            }
            .listStyle(.insetGrouped)
            .screenTitle(Copy.phoneSettingsTitle())
            .searchable(text: $query, placement: .toolbar, prompt: Copy.phoneSettingsSearch())
            .searchMinimized()
            .navigationDestination(for: SettingsRoute.self) { SettingsPageScreen(route: $0, servers: servers) }
            .navigationDestination(for: SettingsChoice.self) { SettingsChoiceScreen(choice: $0) }
            .chatDestinations(servers: servers, list: list)
        }
        .opensChats($path)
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
