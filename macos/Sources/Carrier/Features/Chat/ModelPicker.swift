import CarrierCore
import CarrierUI
import SwiftUI

/// The models each provider offers, for the pickers of a role and of a session: asked of a host's sessions service (the same list the message box shows) and kept in the
/// app's offer store, so the picker has them as soon as it opens. Everything here is one host's (docs/adr/server/0079): its client, and the id its offers are kept under.
@MainActor @Observable final class ModelCatalog {
    /// The catalog of a host, kept so the same one is asked again: the Sessions page's is This Mac's, a project page's is its project's host (docs/adr/server/0080).
    private static var kept: [String: ModelCatalog] = [:]
    static func catalog(forHost id: String) -> ModelCatalog {
        if let known = kept[id] { return known }
        let made = ModelCatalog(hostId: id)
        kept[id] = made
        return made
    }
    /// This Mac's server's, for the pickers of Roles, Watching and the Sessions page, which are its pages.
    static var thisMac: ModelCatalog { catalog(forHost: ServerChoice.thisMacID) }

    /// The host whose providers are listed.
    let hostId: String

    private init(hostId: String) { self.hostId = hostId }

    private(set) var agents: [ChatAgent] = []
    private(set) var offers: [String: [ModelOption]] = [:]
    private(set) var loading = false
    /// The models of Antigravity for a role that each host announced (`harnessModels`: a role names the full id with the level in it, while the chat lists families and levels apart, so the host runs its own CLI), by host id; the picker shows those of the catalog's host.
    private(set) var agyModels: [String: [ModelOption]] = [:]

    /// What the provider with this harness offers; nil while nothing says (no host, or none asked yet).
    func models(forHarness harness: String) -> [ModelOption]? {
        if harness == "agy" {
            return agyModels[hostId].map { models in
                agyFamilies(models).map { ModelOption(id: $0.id, label: $0.label, detail: $0.levels.isEmpty ? nil : Copy.chatPickerLevels(levels: $0.levels.map(levelLabel).joined(separator: ", "))) }
            }
        }
        return chatAgent(forHarness: harness, among: agents).flatMap { offers[$0] }
    }

    func load() async {
        guard loading == false else { return }
        loading = true
        defer { loading = false }
        // a host the app no longer holds has nothing to list
        guard let connection = HostConnections.shared.connection(for: hostId) else { return }
        await loadAgyModels(of: connection)
        let client = connection.client
        guard let found = try? await client.agents() else { return }
        agents = found
        for agent in found where agent.found {
            if let kept = AgentOfferStore.shared.offer(agent.name, host: connection.id) { offers[agent.name] = modelOptions(kept) }
        }
        for agent in found where agent.found {
            if let offer = try? await AgentOfferStore.shared.refresh(agent.name, host: connection.id, client: client) { offers[agent.name] = modelOptions(offer) }
        }
    }
}

extension ModelCatalog {
    /// Antigravity's families with their levels, for the slider: those of the catalog's host.
    var agyFamilyList: [AgyFamily] { agyFamilies(agyModels[hostId] ?? []) }

    /// What the host announced for Antigravity: what the app kept for it shows first, and the host is asked again only when its offers say an Antigravity account was found (it runs its own CLI; the app runs nothing). A host that
    /// does not answer the request, or has no such account, leaves the picker with no Antigravity families.
    fileprivate func loadAgyModels(of host: HostConnection) async {
        let store = AgentOfferStore.shared
        agyModels[host.id] = store.harnessModels("agy", host: host.id)
        guard host.offers?.hasFoundAccount(ofHarness: "agy") == true else { return }
        if let models = try? await store.refreshHarnessModels("agy", host: host.id, client: host.client) { agyModels[host.id] = models }
    }
}

/// A level of reasoning in words ("xhigh" is "Extra high").
private func levelLabel(_ id: String) -> String { effortSteps().first { $0.id == id }?.label ?? id }

/// What a choice in the picker asks for.
enum ModelPick {
    /// an account and, with it, the model: they change together, since a model belongs to one provider
    case account(String, model: String?)
    /// a level of reasoning; "" is the CLI's own
    case effort(String)
    /// Follow what the role is everywhere else: no provider and no model of its own
    case inherit
    case none
}

/// What a role follows when it names nothing of its own (a repo's role follows the global one).
struct PickerInherited {
    var provider: String?
    var model: String?
    var effort: String?
    /// What it follows, in the words of the list's first row.
    var follows = Copy.chatPickerGlobalRole()

    var text: String { [provider, model, effort].compactMap { $0 }.filter { $0.isEmpty == false }.joined(separator: " · ") }
}

/// The model of a role, or of a step of its failover, as a pill with the provider's mark, the model and the reasoning; it opens the panel the
/// chat's message box has (`ModelPanel.swift`): the providers that can work as tabs, the models and the reasoning. A role runs on its own, so the
/// panel says its access is full, where the chat lets the person choose it.
struct ModelPickerButton: View {
    @Environment(\.pieceTheme) private var theme
    let provider: String?
    let model: String?
    var effort: String?
    let accounts: [PickerAccount]
    let catalog: ModelCatalog
    /// The note that a role's access is full: the chat's panel leaves it out, since the person chooses the access there.
    var showsAccess = true
    /// With `showsAccess` off: the access options of the provider (the chat's rows), by their option id, and what moving one asks for.
    var accessScales: [OptionScale] = []
    var chooseAccess: (String, String) -> Void = { _, _ in }
    /// The picker lists the providers of the catalog's host (`ModelCatalog` asks it, docs/adr/server/0079), so its marks and names are that host's.
    private var host: String { catalog.hostId }
    /// A role that may name no effort (a failover step, a repo's role): the first level then says what it does.
    var effortFallback: (label: String, detail: String)?
    /// Set for a repo's role: the first row of the list is "Same as everywhere", and the pill shows what that is.
    var inherited: PickerInherited?
    /// The pill takes the width it is given (a form), where in a row it has a width of its own.
    var fill = false
    /// A step may name no model and take the account's own: the first row of the list says so, and so does the pill.
    var allowsDefaultModel = false
    /// Set for a step that may be taken away (the second): the row at the foot that does it.
    var noneTitle: String?
    var placeholder = Copy.chatPickerChoose()
    let pick: (ModelPick) -> Void

    @State private var open = false
    @State private var viewing: String?
    @State private var query = ""
    /// The person asked to type a model the list does not have.
    @State private var typing = false

    /// What the role is now: its own value, else what it follows.
    private var shownProvider: String? { provider ?? inherited?.provider }
    private var shownModel: String? { model ?? (provider == nil ? inherited?.model : nil) }
    private var shownEffort: String? { effort ?? inherited?.effort }
    private var followsAll: Bool { inherited != nil && provider == nil && model == nil }
    /// The account whose models are ticked: the role's own (a model of its own on the followed account counts for it).
    private var ownAccount: String? { provider ?? (model != nil ? inherited?.provider : nil) }

    private var current: PickerAccount? { accounts.first { $0.name == shownProvider } }
    /// Antigravity names the level of reasoning in the model's id: the list is of families and the reasoning row picks the level.
    private var currentIsAgy: Bool { current?.harness == "agy" }
    /// The tab shown: the one the person went to, else the role's own account, else the first.
    private var shownName: String? { viewing ?? shownProvider ?? accounts.first?.name }

    var body: some View {
        Button {
            viewing = nil
            query = ""
            typing = false
            open.toggle()
        } label: { pill }
            .buttonStyle(SelectButtonStyle())
            .popover(isPresented: $open, arrowEdge: .bottom) { panel }
            .help(Copy.chatPickerHelp()).accessibilityLabel(Copy.chatPickerHelp())
            .accessibilityValue([shownProvider, modelText, effortText].compactMap { $0 }.joined(separator: ", "))
    }

    // MARK: the pill

    private var modelText: String? {
        guard shownProvider != nil else { return nil }
        guard let model = shownModel else { return allowsDefaultModel ? Copy.chatPickerDefaultModel() : nil }
        if currentIsAgy { return catalog.agyFamilyList.first { $0.id == splitAgyID(model).family }?.label ?? model }
        return current.flatMap { catalog.models(forHarness: $0.harness) }?.first { $0.id == model }.map { $0.label.replacingOccurrences(of: " (recommended)", with: "") } ?? model
    }

    private var effortText: String? {
        guard shownProvider != nil else { return nil }
        // for Antigravity the level is part of the model's id
        if currentIsAgy { return shownModel.flatMap { splitAgyID($0).level }.map(levelLabel) }
        if effortFallback != nil, (shownEffort ?? "").isEmpty { return nil }
        return effortSteps().first { $0.id == (shownEffort ?? "") }?.label
    }

    private var pill: some View {
        HStack(spacing: Tokens.Space.s8) {
            if let current { AccountMark(account: current.name, host: host, icon: current.icon, size: 14) }
            HStack(spacing: Tokens.Space.s5) {
                if followsAll {
                    Text(Copy.chatPickerSameEverywhere()).lineLimit(1)
                    Text("·").foregroundStyle(.secondary)
                }
                // whose model it is first (two logins of one provider have one mark), then the model, then how hard it thinks
                if let shownProvider {
                    Text(shownProvider).foregroundStyle(.secondary).lineLimit(1)
                    Text("·").foregroundStyle(.secondary)
                }
                Text(modelText ?? (shownProvider == nil ? placeholder : Copy.chatPickerNoModel())).lineLimit(1)
                if let effortText {
                    Text("·").foregroundStyle(.secondary)
                    Text(effortText).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            // the chevrons after the words, as the Mac's pop-up has them
            SelectChevron()
        }
        // in a form the words end at the right edge of the row, where the other selects do; long ones are cut
        .frame(maxWidth: fill ? .infinity : nil, alignment: .trailing)
    }

    // MARK: the panel

    private var panel: some View {
        VStack(spacing: Tokens.Space.none) {
            AccountTabs(
                tabs: accounts.map { ProviderTab(name: $0.name, icon: $0.icon, note: $0.ready ? nil : Copy.chatPickerNotSignedIn(account: $0.name), faint: $0.ready == false) },
                host: host, shown: shownName, marked: shownProvider
            ) { viewing = $0; query = ""; typing = false }
            if showsSearch {
                TextField(Copy.chatPickerSearch(), text: $query).settingsField(icon: .search).padding(.horizontal, Tokens.Space.s8).padding(.top, Tokens.Space.s8).keepsPanelWidth()
            }
            list.keepsPanelWidth()
            Divider()
            if currentIsAgy { agyReasoning } else { reasoning }
            if showsAccess { accessNote } else {
                ForEach(accessScales) { scale in
                    ChoiceRow(scale: scale, describes: true, color: riskTint) { index in if scale.steps.indices.contains(index) { chooseAccess(scale.id, scale.steps[index].id) } }
                }
            }
            if let noneTitle, shownProvider != nil {
                Button { pick(.none); open = false } label: { Label(noneTitle, icon: .close).labelStyle(.titleAndIcon).frame(maxWidth: .infinity, alignment: .leading) }
                    .buttonStyle(CarrierButtonStyle(.ghost)).padding(.horizontal, Tokens.Space.s12).padding(.vertical, Tokens.Space.s8)
                    .overlay(alignment: .top) { Divider() }
            }
        }
        .modelPanelWidth()
        .frame(height: modelPanelHeight(accessScales: accessScales.count) + (noneTitle == nil ? 0 : 36))
        .writingToolsBehavior(.disabled)
        .task { await catalog.load() }
    }

    private var reasoning: some View {
        let steps = effortSteps()
        let fallback = (effort ?? "").isEmpty ? effortFallback : nil
        return ChoiceRow(
            scale: OptionScale(id: "effort", title: Copy.chatComposerReasoning(), steps: steps.map { OptionRow.Choice(id: $0.id, label: $0.label, ticked: $0.id == (effort ?? "")) }),
            note: fallback?.detail,
            color: { _, _, scheme in theme.accentRGBA(scheme) },
            commit: { index in if steps.indices.contains(index) { pick(.effort(steps[index].id)) } }
        )
    }

    /// Antigravity's reasoning: the levels the family of the chosen model has, and picking one writes that family at the new level.
    private var agyReasoning: some View {
        let split = shownModel.map(splitAgyID)
        let family = catalog.agyFamilyList.first { $0.id == split?.family }
        let levels = family?.levels ?? []
        return ChoiceRow(
            scale: OptionScale(id: "effort", title: Copy.chatComposerReasoning(), steps: levels.map { OptionRow.Choice(id: $0, label: levelLabel($0), ticked: $0 == split?.level) }),
            note: levels.isEmpty ? Copy.chatComposerNoLevels() : nil,
            color: { _, _, scheme in theme.accentRGBA(scheme) },
            commit: { index in
                guard let family, let account = shownProvider, levels.indices.contains(index) else { return }
                pick(.account(account, model: family.id + "-" + levels[index]))
            }
        )
    }

    /// The search is there for a long list, for a provider with no list (the name is typed) and when the person asks to type one.
    private var showsSearch: Bool {
        guard let viewed else { return false }
        let options = listed(viewed)
        return typing || options.map { $0.count > modelSearchThreshold } ?? true
    }

    /// A role runs on a local model through an account that names its server, so its picker lists none.
    private func listed(_ account: PickerAccount) -> [ModelOption]? {
        catalog.models(forHarness: account.harness)?.filter { showsAccess == false || $0.local != true }
    }

    private var viewed: PickerAccount? { accounts.first { $0.name == shownName } }

    @ViewBuilder private var list: some View {
        if let viewed {
            let options = listed(viewed)
            let needle = query.trimmingCharacters(in: .whitespaces)
            let shown = (options ?? []).filter { needle.isEmpty || $0.label.localizedCaseInsensitiveContains(needle) || $0.id.localizedCaseInsensitiveContains(needle) }
            let isCurrent = viewed.name == ownAccount
            // a model the file names that the provider does not list stays, so what is written is seen
            let viewedIsAgy = viewed.harness == "agy"
            // for Antigravity the list is of families: the model's id is the family and a level
            let chosenId = model.map { viewedIsAgy ? splitAgyID($0).family : $0 }
            let custom = isCurrent ? model.flatMap { model in (options ?? []).contains { $0.id == (viewedIsAgy ? splitAgyID(model).family : model) } ? nil : model } : nil
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                    if let inherited, needle.isEmpty {
                        ModelRow(title: Copy.chatPickerSameEverywhere(), hint: inherited.text.isEmpty ? Copy.chatPickerFollows(follows: inherited.follows) : Copy.chatPickerFollowsWith(follows: inherited.follows, text: inherited.text), ticked: followsAll) { pick(.inherit) }
                    }
                    if allowsDefaultModel, needle.isEmpty {
                        ModelRow(title: Copy.chatPickerDefaultModel(), hint: Copy.chatPickerDefaultDetail(account: viewed.name), ticked: isCurrent && model == nil) { pick(.account(viewed.name, model: nil)) }
                    }
                    if let custom, needle.isEmpty || custom.localizedCaseInsensitiveContains(needle) {
                        ModelRow(title: custom, hint: Copy.chatPickerNamedInFile(), ticked: true) { pick(.account(viewed.name, model: custom)) }
                    }
                    ForEach(modelGroups(shown, local: { $0.local == true }), id: \.title) { group in
                        if let title = group.title { ModelGroupTitle(text: title) }
                        ForEach(group.models) { option in
                            ModelRow(title: option.label, hint: option.detail, ticked: isCurrent && option.id == chosenId) {
                                if viewedIsAgy, let family = catalog.agyFamilyList.first(where: { $0.id == option.id }) {
                                    pick(.account(viewed.name, model: agyModelID(family, keeping: model.flatMap { splitAgyID($0).level })))
                                } else {
                                    pick(.account(viewed.name, model: option.id))
                                }
                            }
                        }
                    }
                    // a model the list does not have can still be used: the search words are taken as its name
                    if needle.isEmpty == false, (options ?? []).contains(where: { $0.id.lowercased() == needle.lowercased() }) == false, needle != custom {
                        ModelRow(title: Copy.chatPickerUse(name: needle), hint: Copy.chatPickerUseDetail(), ticked: false) { pick(.account(viewed.name, model: needle)) }
                    }
                    if showsSearch == false {
                        HoverRow(action: { typing = true }) { _ in
                            Text(Copy.chatPickerOther()).scaledFont(13).foregroundStyle(.secondary).padding(.leading, Tokens.Space.s28).frame(height: 29)
                        }
                    }
                    if options == nil {
                        Text(catalog.loading ? Copy.chatPickerLooking() : Copy.chatPickerNoList())
                            .scaledFont(12).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(Tokens.Space.s16)
                    } else if shown.isEmpty && needle.isEmpty && allowsDefaultModel == false && custom == nil {
                        Text(Copy.chatPickerNoModelsListed()).scaledFont(12).foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(Tokens.Space.s16)
                    }
                }
                .padding(Tokens.Space.s5)
            }
            .frame(maxHeight: .infinity)
        } else {
            Text(Copy.chatPickerNoProvider()).scaledFont(12).foregroundStyle(.secondary).multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, maxHeight: .infinity).padding(Tokens.Space.s20)
        }
    }

    /// A role is an autonomous task: nobody is there to approve a change, so its access is full and not a choice.
    private var accessNote: some View {
        HStack(spacing: Tokens.Space.s8) {
            PanelTitle(text: Copy.chatComposerAccess())
            Spacer(minLength: 8)
            Label(Copy.chatPickerFullAccess(), icon: .lockOpen).labelStyle(.titleAndIcon).scaledFont(12, weight: .semibold).foregroundStyle(.orange)
        }
        .padding(.horizontal, Tokens.Space.s12).padding(.vertical, Tokens.Space.s10)
        .overlay(alignment: .top) { Divider() }
        .help(Copy.chatPickerFullAccessNote())
        .accessibilityElement(children: .combine).accessibilityHint(Copy.chatPickerFullAccessNote())
    }
}
