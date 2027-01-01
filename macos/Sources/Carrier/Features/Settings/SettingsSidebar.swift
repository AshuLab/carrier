import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

// The sidebar of the Settings window: its pages in groups, and what the search found when there is a query.

/// The pages in groups, as the sidebar of System Settings lists its own: a colored tile with the page's symbol before its name. A divider separates the
/// server's side (the Server tile, Remote Hosts, Work and Automation) from this app's (ADR 0080).
struct SettingsSidebar: View {
    let navigator: SettingsNavigator
    @Binding var query: String
    @ObservedObject private var setup = SetupController.shared
    @ObservedObject private var permissions = PermissionsStatus.shared
    private let serverStatusModel = ServerStatusModel.shared
    // what hides the rows of Blocks and Command line from the search: read here so the list redraws when the buttons under it set them
    @AppStorage(Preference.terminalStyle) private var terminalStyle
    @AppStorage(Preference.terminalShellIntegration) private var terminalIntegration

    var body: some View {
        if query.trimmingCharacters(in: .whitespaces).isEmpty { pages } else { results }
    }

    private var pages: some View {
        List(selection: Binding(get: { navigator.page }, set: { if let page = $0 { navigator.go(page) } })) {
            ForEach(SettingsPage.Group.allCases, id: \.self) { group in
                if let heading = group.heading() {
                    Section(heading) { rows(group) }
                } else {
                    Section { rows(group) }
                }
            }
        }
        .listStyle(.sidebar)
        // the theme's color, as the main window's sidebar has it, and not the system's material
        .scrollContentBackground(.hidden).themedSidebarBackground()
        // the badge of Permissions is what macOS says now, which is read when the window opens and each time Carrier comes back to the front
        .task { permissions.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in permissions.refresh() }
    }

    /// The providers, accounts and servers of this Mac, which the static index cannot know: the Providers page's own answer, when it has one.
    private var providersEntries: [SettingsEntry] {
        guard case .reply(let reply) = ThisMacStores.providers.outcome, reply.problem == nil else { return [] }
        return providersSearchEntries(providersPage(reply))
    }

    /// The extra reviewers of the file, by name, which the static index cannot know.
    private var rolesEntries: [SettingsEntry] { EngineConfigStore.shared.file(host: HostConnections.shared.thisMac.id).map { rolesSearchEntries(config: $0) } ?? [] }

    /// What the search found, under the pages it is in; choosing one opens the page and shows the row.
    @ViewBuilder private var results: some View {
        let offered = HostConnections.shared.thisMacOffersScratch
        let all = settingsResults(query, in: settingsIndex + rolesEntries + providersEntries)
            .filter { scratchResultIsListed($0, offered: offered) && fleetActivityResultIsListed($0, offered: FleetActivityKeeper.isOffered) }
        let hidden = terminalHiddenCauses(style: terminalStyle, integration: terminalIntegration)
        // the rows of a screen that is hidden are not listed, and the list says so
        let found = all.filter { terminalResultIsListed($0, hidden: hidden) }
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        if all.isEmpty {
            EmptyStateView.noResults(query: query) { query = "" }.frame(maxHeight: .infinity, alignment: .top)
        } else {
            List {
                ForEach(SettingsPage.allCases.filter { page in found.contains { $0.page == page } }, id: \.self) { page in
                    Section {
                        ForEach(found.filter { $0.page == page }) { entry in
                            Button {
                                navigator.open(entry)
                                query = ""
                            } label: {
                                VStack(alignment: .leading, spacing: Tokens.Space.s1) {
                                    Text(marked(entry.title, words: words))
                                    Text(marked(entry.isPage ? entry.detail : [entry.group, entry.detail].filter { !$0.isEmpty }.joined(separator: " · "), words: words))
                                        .scaledFont(11).foregroundStyle(.secondary).lineLimit(1)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    } header: {
                        Label { Text(page.title()) } icon: { SettingsTile(icon: page.icon, tint: page.tint) }
                    }
                }
                if found.count < all.count {
                    Section {
                        AlertView(icon: .lock, line: Copy.terminalResultsHidden())
                            .actions { ForEach(hidden, id: \.self) { cause in Button(cause.button()) { cause.fix() } } }
                            .plain()
                    }
                }
            }
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden).themedSidebarBackground()
        }
    }

    /// The words of the search shown on what matched them.
    private func marked(_ text: String, words: [String]) -> AttributedString {
        var out = AttributedString(text)
        for word in words {
            var from = out.startIndex
            while let found = out[from...].range(of: word, options: [.caseInsensitive, .diacriticInsensitive]) {
                out[found].backgroundColor = Color.yellow.opacity(0.45)
                from = found.upperBound
            }
        }
        return out
    }

    @ViewBuilder private func rows(_ group: SettingsPage.Group) -> some View {
        // the divider is the first row of the first group of the app's side: not a page, so it is not selectable and the arrow keys pass over it
        if group == SettingsPage.Group.allCases.first(where: { !$0.isServerSide }) {
            Divider().padding(.horizontal, Tokens.Space.s2).selectionDisabled().listRowSeparator(.hidden).accessibilityHidden(true)
        }
        ForEach(SettingsPage.pages(in: group), id: \.self) { page in
            if page == .server {
                serverRow
            } else {
                row(page)
            }
        }
    }

    /// The server's row: first, with a bigger tile, and its state under the name. It is read when the window opens and when the app comes back to the front.
    private var serverRow: some View {
        let status = serverStatusModel.status
        return ServerBlock(
            title: SettingsPage.server.title(), detail: serverBlockLine(status, version: serverStatusModel.version), dot: serverTone(status).color
        )
        .tag(SettingsPage.server).help(SettingsPage.server.detail())
            // what Carrier is missing is fixed on the Server page (Programs): the tile says so, as the badge of a row does
            .badge(missing)
        .task { await serverStatusModel.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in Task { await serverStatusModel.refresh() } }
    }

    private func row(_ page: SettingsPage) -> some View {
        Label { Text(page.title()) } icon: { SettingsTile(icon: page.icon, tint: page.tint) }.tag(page).help(page.detail())
            // Permissions counts what macOS has not allowed
            .badge(page == .permissions ? permissions.attention.count : 0)
    }

    private var missing: Int { readinessBanner(missing: setup.missing, detecting: setup.detecting).state == .missing ? 1 : 0 }
}

/// The tile before a page's name, drawn as the icons of System Settings are: a squircle in the page's bright color, lighter at the top and deeper at the
/// foot, with a soft sheen over its upper half and one dark hairline around it, and the symbol in white. The hairline is one stroke and the sheen a fill,
/// with no light line along the edge, because a light line of half a point shows as a ragged white border.
struct SettingsTile: View {
    let icon: AppIcon
    let tint: Color
    /// 20 before a page's name in the sidebar, 28 before a row of two lines.
    var side: CGFloat = 20

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: side > 20 ? Tokens.Radius.control : Tokens.Radius.small, style: .continuous)
        Glyph(icon, size: side * 0.6).foregroundStyle(.white)
            .shadow(color: .black.opacity(0.25), radius: 0.5, y: 0.5)
            .frame(width: side, height: side)
            .background(shape.fill(LinearGradient(colors: [tint.mix(with: .white, by: 0.18), tint.mix(with: .black, by: 0.1)], startPoint: .top, endPoint: .bottom)))
            .overlay(shape.fill(LinearGradient(colors: [.white.opacity(0.16), .white.opacity(0)], startPoint: .top, endPoint: .center)))
            .overlay(shape.strokeBorder(Color.black.opacity(0.22), lineWidth: 0.5))
            // the sidebar's own space between a tile and the name is tight for a tile this small
            .padding(.trailing, Tokens.Space.s2)
            .accessibilityHidden(true)
    }
}

extension SettingsPage {
    /// The color of the page's tile in the sidebar.
    var tint: Color {
        switch self {
        case .general, .keybindings: .gray
        case .providers: .purple
        case .appearance, .about: .blue
        case .notifications: .red
        case .dictation: .pink
        case .calls: .green
        case .keepAwake: Color.yellow.mix(with: .orange, by: 0.3)
        case .chat, .servers: .teal
        case .server: .accentColor
        case .sessions: .indigo
        case .projects: Color.mint.mix(with: .green, by: 0.25)
        case .sidebar: .cyan
        case .terminal: Color(Tokens.Tile.terminal)
        case .roles, .audio: .orange
        case .identities: .indigo
        case .watching: .green
        case .behavior: Color.brown.mix(with: .orange, by: 0.35)
        case .permissions: .orange
        }
    }
}
