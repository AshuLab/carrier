import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// The Identities page of Settings (docs/macos/settings-carrier.md#identities), two kinds of screen, each a place of the window's history (‹ ›): the list of
/// every GitHub profile a role can sign as (the bots of the Agent Forge registry and the person's own gh login) with the roles that sign as each, and one
/// identity's own screen (`SettingsPlace(.identities, path: [key])`, `RoleIdentity.key`). It reads what This Mac's server says: its `engine.json` (`getEngineConfig`), and its Agent Forge registry (`listForgeAgents`)
/// (`identitiesPage`, tested in `IdentitiesPageTests`). The one thing it writes is the identity Fleet reads GitHub as; a role picks its identity on its own screen.
/// The toolbar has the page's action: Create a bot… on the list, Open on GitHub on a bot's screen (as Watching's). The page has no automated test.
struct IdentitiesTabView: View {
    /// Where the page is: nothing for the list, or the key of an identity.
    var place = SettingsPlace(.identities)
    var go: (SettingsPlace) -> Void = { _ in }
    @ObservedObject private var start = StartController.shared
    @StateObject private var github = EngineIdentityStore()
    @Environment(\.settingsHeaderButtons) private var headerButtons
    @State private var owner = UUID()
    /// why Terminal did not open on Create a bot…
    @State private var createFailure: String?

    /// nil while the server does not give the file (it does not answer, the file has a problem or there is none)
    private var page: IdentitiesPage? {
        guard let file = EngineConfigStore.shared.file(host: HostConnections.shared.thisMac.id) else { return nil }
        return identitiesPage(config: file, bots: ThisMacStores.forgeBots, identityFailure: github.failure)
    }

    var body: some View {
        let page = page
        let chosen = place.path.first.flatMap { key in page?.rows.first { $0.id == key } }
        SettingsPageBody {
            if let page {
                if let chosen { screen(chosen) } else { list(page) }
                ReloadNote(ReloadStatus.shared)
            } else if ThisMacStores.engineConfig.note() != nil {
                ServerReadNotice(read: ThisMacStores.engineConfig) { load() }
            } else if case .value = ThisMacStores.engineConfig {
                Label(Copy.lifecycleEngineNotConfigured(), icon: .warningFilled)
                    .scaledFont(12).foregroundStyle(.orange)
            }
        }
        .id(chosen?.id)
        .preference(key: SettingsTitleKey.self, value: chosen.map { SettingsTitle(text: $0.title(), subtitle: $0.kind()) })
        .onAppear {
            load()
            publishHeader(chosen)
        }
        .onChange(of: headerButtonsNow(chosen).map(\.button)) { publishHeader(chosen) }
        .onChange(of: place) { publishHeader(chosen) }
        .onDisappear { headerButtons?.clear(owner) }
        .onChange(of: start.configExists) { load() }
        // back from Terminal, where a bot was created, or an editor, where the config may have changed
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in load() }
    }

    private func load() {
        Task {
            await ThisMacStores.readEngineConfig()
            await ThisMacStores.readForgeAgents()
        }
    }

    // MARK: the toolbar

    /// The pills of the toolbar: Create a bot… on the list; Open on GitHub on a bot's screen, when its name is one GitHub accepts.
    private func headerButtonsNow(_ chosen: IdentityRow?) -> [(button: SettingsHeaderButton, run: () -> Void)] {
        guard page != nil else { return [] }
        guard let chosen else { return [(SettingsHeaderButton(title: Copy.identitiesCreateBotTitle(), icon: .plus, help: Copy.identitiesCreateBotHelp()), createBot)] }
        guard let url = chosen.gitHubURL else { return [] }
        return [(SettingsHeaderButton(title: Copy.identitiesOpenOnGitHub(), icon: .externalLink), { NSWorkspace.shared.open(url) })]
    }

    private func publishHeader(_ chosen: IdentityRow?) { headerButtons?.set(owner, headerButtonsNow(chosen)) }

    /// Terminal opens on `agent-forge add` (`createBotInTerminal`); the page reads the registry again when the app is active, so the new bot shows without a refresh button.
    /// Under `--fixture` the opener only says what it would have run.
    private func createBot() {
        do {
            try createBotInTerminal(opener: CommandLine.arguments.contains("--fixture") ? FixtureTerminalOpener() : WorkspaceTerminalOpener())
            createFailure = nil
        } catch {
            NSLog("Carrier: create a bot in Terminal failed: %@", String(describing: error))
            createFailure = Copy.rolesCouldNotOpenTerminal()
        }
    }

    // MARK: the list

    @ViewBuilder private func list(_ page: IdentitiesPage) -> some View {
        let footer = page.registryNote ?? Copy.identitiesFooter()
        SettingsGroup(id: "who-signs", title: Copy.identitiesGroupWho(), footer: footer) {
            ForEach(Array(page.rows.enumerated()), id: \.element.id) { index, row in
                IdentityListRow(row: row, first: index == 0) { go(SettingsPlace(.identities, path: [row.id])) }
            }
        }
        if let createFailure { ProblemLine(text: createFailure) }
        SettingsGroup(id: page.readsAs.id, title: page.readsAs.title) {
            ForEach(Array(page.readsAs.rows.enumerated()), id: \.element.title) { index, row in
                SettingsTabRow(id: row.id.rawValue, title: row.title, detail: row.detail, first: index == 0, problem: row.problem) { identityChoice(row.title) }
            }
        }
    }

    /// The default first, then the profiles of the file; an undeclared one the file names is on the list too (`EngineIdentity.choices`).
    private func identityChoice(_ title: String) -> some View {
        let identity = github.identity
        return ChoicePopUp(
            label: title,
            options: EngineIdentity.options(identity),
            selection: Binding(get: { identity?.current }, set: { if $0 != identity?.current { github.choose($0) } })
        )
        .disabled(identity == nil)
    }

    // MARK: an identity's screen

    @ViewBuilder private func screen(_ row: IdentityRow) -> some View {
        SettingsGroup(title: "") { IdentityHero(row: row) }
        SettingsGroup(id: "signs-as", title: Copy.identitiesGroupSignsAs()) {
            if row.signsAs.isEmpty {
                SettingsTabRow(title: Copy.identitiesNoRole(), detail: Copy.identitiesNoRoleSigns(), first: true) { EmptyView() }
            }
            ForEach(Array(row.signsAs.enumerated()), id: \.element.id) { index, link in
                NavigationRow(title: link.title(), detail: link.detail(), first: index == 0, action: { open(link) }) { EmptyView() }
            }
        }
    }

    /// A role that signs as the identity opens its screen: Roles' own, or the repo's for a role (or a list of extra reviewers) the repo has of its own.
    private func open(_ link: IdentityRoleLink) { go(link.place) }
}

/// An identity of the list: its picture, name and kind, and the roles that sign as it as chips ("No role" when none does); a button that opens its screen.
private struct IdentityListRow: View {
    let row: IdentityRow
    let first: Bool
    let open: () -> Void

    var body: some View {
        NavigationRow(
            title: row.title(), detail: row.kind(), leading: IdentityAvatar(row: row, size: 38), first: first, action: open
        ) {
            FlowLayout(spacing: Tokens.Space.s4) {
                if row.signsAs.isEmpty {
                    StatusChip(text: Copy.identitiesNoRole(), tint: .secondary)
                } else {
                    ForEach(row.signsAs) { StatusChip(text: $0.title(), tint: .blue) }
                }
            }
            .frame(maxWidth: 280, alignment: .trailing)
        }
    }
}

/// An identity's picture as the roles draw it, with no account in its corner.
private struct IdentityAvatar: View {
    let row: IdentityRow
    let size: CGFloat

    var body: some View { RoleAvatar(identity: row.identity, appId: row.appId, size: size) }
}

/// The top of an identity's screen: its picture, name, kind and, for a bot, its GitHub App id.
private struct IdentityHero: View {
    let row: IdentityRow

    var body: some View {
        HStack(spacing: Tokens.Space.s16) {
            IdentityAvatar(row: row, size: 64)
            VStack(alignment: .leading, spacing: Tokens.Space.s3) {
                Text(row.title()).scaledFont(16, weight: .bold).lineLimit(1).truncationMode(.middle)
                Text(row.kind()).scaledFont(12).foregroundStyle(.secondary).lineLimit(1)
                if let app = row.appLine() { Text(app).scaledFont(11.5, design: .monospaced).foregroundStyle(.secondary).lineLimit(1).textSelection(.enabled) }
            }
            Spacer(minLength: 8)
        }
        .padding(.vertical, Tokens.Space.s6)
        .accessibilityElement(children: .combine)
    }
}
