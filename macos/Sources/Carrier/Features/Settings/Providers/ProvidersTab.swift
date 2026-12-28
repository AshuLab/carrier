import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// The Providers page of Settings (docs/specs/providers-in-settings.md), three screens of one form, each a place of the window's history (‹ ›):
/// the list of providers (the accounts that need someone first, the providers with how many accounts each has, the local servers), one provider
/// (its accounts, each with its own 5h and Weekly usage, and its version) and one account (its editor, with Save in the toolbar). The rows and
/// the numbers are `providersDirectory`'s and `providersPage`'s; the page has no automated test of its own.
struct ProvidersTabView: View {
    /// Where the page is: nothing, a provider, or an account of it (or a form that adds one).
    let place: SettingsPlace
    let go: (SettingsPlace) -> Void
    let back: () -> Void
    /// Use in a role… on an account no role names: opens the Roles page.
    let openRoles: () -> Void
    let store = ThisMacStores.providers
    private let usage = HostConnections.shared.thisMac.usage
    @State private var looking = false
    /// What went wrong opening Terminal, said under the group that has the button that asked.
    @State private var failure: (action: ProviderAction, words: String)?
    @State private var filter = ""
    @State private var showsAllAttention = false
    /// A write closed the editor: what the engine says of it comes after, and must survive the move to the provider's screen.
    @State private var keepsMessage = false

    /// The path of the form that adds an account to a provider: `[provider, "+"]`.
    static let addAccountPath = "+"
    private static let othersPath = "others"
    private static let attentionShown = 5

    var body: some View {
        let page: ProvidersPage? = if case .reply(let reply) = store.outcome, reply.problem == nil { providersPage(reply) } else { nil }
        SettingsPageBody {
            if let note = store.outcome.note() {
                if store.outcome == .unasked {
                    SettingsGroup(title: "") { EmptyLine(note, loading: true) }
                } else {
                    SettingsGroup(title: "", card: false) { AlertView(.warning, line: note) }
                    checkGroup
                }
            }
            if let page { screen(page) }
        }
        .preference(key: SettingsTitleKey.self, value: page.flatMap(title))
        .task { await look() }
        // what a screen said (a refusal of the editor, the engine's answer to a save) belongs to that screen: it does not follow the person to another or
        // out of the page. Only the close after a successful write keeps it, since the engine answers after the editor is gone
        .onDisappear { store.dismissProblem() }
        .onChange(of: place) {
            failure = nil
            if keepsMessage { keepsMessage = false } else { store.dismissProblem() }
        }
        // back from Terminal or an editor, where a login or a file may have changed
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in Task { await look() } }
    }

    /// `refresh` skips the host's minute of cache for the quotas (Check again); otherwise the page takes what it has.
    private func look(refresh: Bool = false) async {
        looking = true
        await store.load()
        // the quotas belong to the accounts the page lists: asked with them, once
        await usage.load(refresh: refresh)
        looking = false
    }

    /// Check again, on every screen that has none of its own: after Carrier starts a server or a CLI is installed, the page can be asked to look.
    private var checkButton: some View {
        CheckAgainButton(checking: looking) { Task { await look(refresh: true) } }
    }

    private var checkGroup: some View {
        SettingsGroup(title: "") {
            SettingsTabRow(title: Copy.providersLookAgain(), detail: Copy.providersLookAgainDetail(), first: true) { checkButton }
        }
    }

    private func here(_ path: String...) -> SettingsPlace { SettingsPlace(.providers, path: path) }

    /// What the editors call once their write went through: back to the provider, keeping what the engine will say of it.
    private func leaveAfterWrite() {
        keepsMessage = true
        back()
    }

    // MARK: which screen

    @ViewBuilder private func screen(_ page: ProvidersPage) -> some View {
        if place.path.first == Self.othersPath {
            SettingsGroup(title: "", footer: Copy.providersOthersFooter()) { otherRows(page.others) }
            checkGroup
        } else if let id = place.path.first, let tool = (page.tools + page.others).first(where: { $0.id == id }) {
            if place.path.count > 1, place.path[1] == Self.addAccountPath {
                AddAccountForm(harness: tool.id, store: store, close: leaveAfterWrite)
            } else if place.path.count > 1, let account = tool.accounts.first(where: { $0.name == place.path[1] }) {
                accountScreen(tool, account)
            } else {
                providerScreen(tool)
            }
        } else if let id = place.path.first, let server = page.servers.first(where: { $0.id == id }) {
            serverScreen(server, agents: page.tools.filter { localModelAgents.contains($0.id) && $0.status != .missing })
        } else {
            directory(page)
        }
    }

    /// What the toolbar says of the screen: the provider's name and how many accounts it has, the account's name and whose it is.
    private func title(_ page: ProvidersPage) -> SettingsTitle? {
        guard let id = place.path.first else { return nil }
        if id == Self.othersPath { return SettingsTitle(text: Copy.providersOthers(), subtitle: Copy.providersNotOnThisMac()) }
        if let tool = (page.tools + page.others).first(where: { $0.id == id }) {
            if place.path.count > 1, place.path[1] == Self.addAccountPath { return SettingsTitle(text: Copy.providersAddAccount(), subtitle: tool.title) }
            if place.path.count > 1, let account = tool.accounts.first(where: { $0.name == place.path[1] }) {
                return SettingsTitle(text: account.title, subtitle: Copy.providersAccountSubtitle(tool: tool.title))
            }
            return SettingsTitle(text: tool.title, subtitle: tool.accounts.isEmpty ? tool.status.text() : Copy.providersAccountCount(count: tool.accounts.count))
        }
        return page.servers.first { $0.id == id }.map { SettingsTitle(text: $0.title, subtitle: $0.status()) }
    }

    // MARK: the list

    @ViewBuilder private func directory(_ page: ProvidersPage) -> some View {
        let list = providersDirectory(page, quotas: usage.quotas, filter: filter, now: Int(Date().timeIntervalSince1970 * 1000))
        // card: false puts it in the section's header, outside the container a grouped form draws behind rows, at a card's width
        SettingsGroup(title: "", card: false) { GlassSearchField(text: $filter, prompt: Copy.providersFilter()) }
        if list.isEmpty {
            SettingsGroup(title: "") { EmptyLine(Copy.providersNothingMatches(filter: filter)) }
        }
        if list.attention.isEmpty == false {
            let shown = showsAllAttention ? list.attention : Array(list.attention.prefix(Self.attentionShown))
            SettingsGroup(id: "accounts-that-need-attention", title: Copy.providersGroupAttention()) {
                ForEach(shown) { item in
                    NavigationRow(
                        title: item.account.title, detail: item.toolTitle, leading: AccountTile(account: item.account.name, icon: item.icon),
                        action: { go(here(item.tool)); go(here(item.tool, item.account.name)) }
                    ) {
                        if item.reason == .signedOut {
                            AccountStateLabel(state: .signedOut)
                        } else if let five = item.usage?.five {
                            UsageMeterLine(label: QuotaKind.fiveHour.title(), shape: five).frame(width: 190)
                        }
                    }
                }
                if list.attention.count > shown.count {
                    Button(Copy.providersShowMore(count: list.attention.count - shown.count)) { showsAllAttention = true }.buttonStyle(CarrierButtonStyle(.ghost))
                }
            }
        }
        if list.providers.isEmpty == false {
            SettingsGroup(id: "ai-providers", title: Copy.providersGroupAI()) {
                ForEach(list.providers) { provider in
                    NavigationRow(
                        title: provider.tool.title, detail: Copy.providersAccountCount(count: provider.accounts),
                        leading: ProviderTile(icon: provider.tool.icon, symbol: nil), action: { go(here(provider.tool.id)) }
                    ) {
                        StateWords(text: provider.summary, mark: provider.mark)
                    }
                }
            }
        }
        if list.others.isEmpty == false {
            SettingsGroup(title: "") {
                if filter.isEmpty {
                    NavigationRow(
                        title: Copy.providersOthers(), detail: list.others.prefix(4).map(\.title).formatted(.list(type: .and, width: .narrow)) + "…",
                        leading: ProviderTile(icon: nil, symbol: .download), action: { go(here(Self.othersPath)) }
                    ) { Text(list.others.count, format: .number).foregroundStyle(.secondary) }
                } else {
                    otherRows(list.others)
                }
            }
        }
        if list.servers.isEmpty == false {
            SettingsGroup(id: "local-servers", title: Copy.providersGroupServers()) {
                ForEach(list.servers) { server in
                    NavigationRow(
                        title: server.title, detail: "", leading: ProviderTile(icon: nil, symbol: server.id == "ollama" ? .server : .desktop),
                        action: { go(here(server.id)) }
                    ) {
                        StateWords(text: server.status(), mark: server.running ? .ok : .off)
                    }
                }
            }
        }
        if filter.isEmpty { textGeneratorsGroup(page) }
        checkGroup
    }

    private func otherRows(_ tools: [ProviderTool]) -> some View {
        ForEach(tools) { tool in
            NavigationRow(title: tool.title, detail: "", leading: ProviderTile(icon: tool.icon, symbol: nil), action: { go(here(tool.id)) }) { StateWords(text: tool.status.text(), mark: .off) }
        }
    }

    // MARK: a provider

    @ViewBuilder private func providerScreen(_ tool: ProviderTool) -> some View {
        switch tool.status {
        case .missing:
            SettingsGroup(title: "") { EmptyStateView(icon: .download, title: Copy.providersNotInstalled(tool: tool.title), line: Copy.providersNotFoundHere()).frame(minHeight: 260) }
            if let install = agentInstall(tool.id) {
                SettingsGroup(title: Copy.providersInstallTitle(), footer: Copy.providersInstallFooter()) {
                    if let command = install.command { OnboardingCommandLine(name: tool.title, command: command).padding(.vertical, Tokens.Space.s4) }
                    SettingsTabRow(title: Copy.providersInstallPage(), detail: install.page.host() ?? "", first: install.command == nil) {
                        Button { NSWorkspace.shared.open(install.page) } label: { Label(Copy.providersInstallOpenPage(), icon: .externalLink) }.buttonStyle(CarrierButtonStyle()).fixedSize()
                    }
                }
            }
            checkGroup
        case .foundNotAdded:
            SettingsGroup(title: "", footer: store.editNote) {
                SettingsTabRow(title: Copy.providersFoundHere(tool: tool.title), detail: Copy.providersNotAddedYet(), first: true) {
                    Button(Copy.providersAdd()) { Task { await store.add(harness: tool.id) } }.buttonStyle(CarrierButtonStyle()).disabled(store.busy)
                }
            }
            .problem(store.addProblem ?? store.editProblem)
            details(tool)
            checkGroup
        default:
            // an editor that closed after a save leaves here what the engine said of it
            SettingsGroup(title: Copy.providersGroupAccounts(), footer: [store.editNote, Copy.providersAccountsFooter()].compactMap { $0 }.joined(separator: "\n")) {
                ForEach(tool.accounts) { account in
                    AccountRow(
                        tool: tool, account: account, usage: accountUsage(account.name, in: usage.quotas, now: Int(Date().timeIntervalSince1970 * 1000)),
                        signIn: { open(.signIn, harness: tool.id, command: account.command, configDir: account.configDir) },
                        edit: { store.dismissProblem(); go(here(tool.id, account.name)) }
                    )
                }
            }
            .below {
                if takesConfigFolder(tool.id) {
                    Button { store.dismissProblem(); go(here(tool.id, Self.addAccountPath)) } label: { Text(Copy.providersAddAccount()) }
                        .buttonStyle(CarrierButtonStyle()).help(Copy.providersAnotherLogin(tool: tool.title))
                }
            }
            .problem(store.editProblem ?? failed(.signIn))
            details(tool)
            checkGroup
        }
    }

    /// The provider's version and path, with Update (it installs, so it opens Terminal on the command), and the way to the history of tokens
    /// and cost, which is the Usage page's.
    @ViewBuilder private func details(_ tool: ProviderTool) -> some View {
        SettingsGroup(title: Copy.providersGroupDetails()) {
            SettingsTabRow(title: Copy.providersVersion(), detail: tool.version ?? Copy.providersNotKnown(), first: true, note: tool.path) {
                if knowsUpdate(tool.id), tool.version != nil || tool.path != nil {
                    Button(Copy.providersUpdate()) { open(.update, harness: tool.id, command: tool.command, configDir: nil) }
                        .buttonStyle(CarrierButtonStyle()).help(Copy.providersUpdateHelp(tool: tool.id))
                }
            }
            SettingsTabRow(title: Copy.providersUsageRow(), detail: Copy.providersTokensOnUsage()) {
                Button(Copy.providersOpenUsage()) { WindowController.shared.showUsage() }.buttonStyle(CarrierButtonStyle()).fixedSize()
            }
        }
        .problem(failed(.update))
    }

    // MARK: an account

    @ViewBuilder private func accountScreen(_ tool: ProviderTool, _ account: ProviderAccount) -> some View {
        if account.state == .signedOut {
            SettingsGroup(title: "") {
                SettingsTabRow(title: Copy.providersStatus(which: .signedOut), detail: Copy.providersSignedOutDetail(), first: true) {
                    Button(Copy.providersSignIn()) { open(.signIn, harness: tool.id, command: account.command, configDir: account.configDir) }
                        .buttonStyle(CarrierButtonStyle())
                }
            }
            .problem(failed(.signIn))
        }
        if account.state == .ready, account.uses.isEmpty {
            SettingsGroup(title: "") {
                SettingsTabRow(title: Copy.providersNotUsed(), detail: Copy.providersUseInRoleDetail(), first: true) {
                    Button(Copy.providersOpenRoles(), action: openRoles).buttonStyle(CarrierButtonStyle())
                }
            }
        }
        AccountEditor(account: account, harness: tool.id, store: store, close: leaveAfterWrite).id(account.name)
    }

    // MARK: a local server

    @ViewBuilder private func serverScreen(_ server: ProviderServer, agents: [ProviderTool]) -> some View {
        if server.running == false {
            SettingsGroup(title: "") { EmptyStateView(icon: .server, title: Copy.providersServerStopped(server: server.title), line: Copy.providersServerStoppedLine(server: server.title)).frame(minHeight: 260) }
        } else if server.models.isEmpty {
            SettingsGroup(title: "") { EmptyStateView(icon: .cube, title: Copy.providersNoModelLoaded(), line: Copy.providersServerNoModelLine(server: server.title)).frame(minHeight: 260) }
        } else {
            SettingsGroup(title: Copy.providersGroupModels(), footer: Copy.providersModelsFooter()) {
                ForEach(Array(server.models.enumerated()), id: \.offset) { index, model in
                    SettingsTabRow(title: model, detail: "", first: index == 0, mono: true) { EmptyView() }
                }
            }
            if agents.isEmpty == false {
                SettingsGroup(title: Copy.providersGroupLocalAgents()) {
                    ForEach(agents) { tool in
                        NavigationRow(title: tool.title, detail: "", leading: ProviderTile(icon: tool.icon, symbol: nil), action: { go(here(tool.id)) }) { Text(tool.status.text()).foregroundStyle(.secondary) }
                    }
                }
            }
        }
        checkGroup
    }

    private func failed(_ action: ProviderAction) -> String? { failure?.action == action ? failure?.words : nil }

    /// Terminal's script and opener are Continue in Terminal's; under `--fixture` the opener only says what it would have run.
    private func open(_ action: ProviderAction, harness: String, command: String?, configDir: String?) {
        let fixture = CommandLine.arguments.contains("--fixture")
        do {
            try providerInTerminal(
                action, harness: harness, command: command, configDir: configDir,
                opener: fixture ? FixtureTerminalOpener() : WorkspaceTerminalOpener()
            )
            failure = nil
        } catch {
            NSLog("Carrier: provider \(action.rawValue) in Terminal failed: %@", String(describing: error))
            failure = (action, error is ProviderCommandError ? Copy.providersTerminalFailed() : Copy.rolesCouldNotOpenTerminal())
        }
    }
}
