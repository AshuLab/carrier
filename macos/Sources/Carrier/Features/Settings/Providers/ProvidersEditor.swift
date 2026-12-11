import CarrierCore
import CarrierUI
import SwiftUI

/// The editor of one account on the Providers page and the form of Add account (docs/specs/providers-in-settings.md), each a screen of the page's
/// form: Save (or Add) is the toolbar's, through `SettingsSave`, and leaving the screen is the window's back. The rules and the writing are
/// `CarrierCore/ProvidersEdit.swift`'s, tested in `ProvidersFileTests`; these views only show the fields, the problem of each in words and
/// Remove. The views have no automated test.
struct AccountEditor: View {
    let account: ProviderAccount
    let harness: String
    let store: ProvidersStore
    let close: () -> Void
    @Environment(\.settingsSave) private var saver
    @State private var owner = UUID()
    /// Which of the two pickers that open in a popover is open.
    @State private var picking: Picking?
    @State private var confirmingRemove = false
    @State private var draft: AccountDraft
    @State private var saved: AccountDraft
    private enum Picking { case icon, color }
    /// Whether providers.json has this account: what the fields show is read from it, and an account it does not have has nothing to edit.
    private let inFile: Bool

    init(account: ProviderAccount, harness: String, store: ProvidersStore, close: @escaping () -> Void) {
        self.account = account
        self.harness = harness
        self.store = store
        self.close = close
        let current = (try? ProvidersFile.current().read()).flatMap { $0 }
        let stored = accountDraft(named: account.name, in: current)
        inFile = stored != nil
        let draft = stored ?? AccountDraft()
        _draft = State(initialValue: draft)
        _saved = State(initialValue: draft)
    }

    /// Eight 30 pt tiles with 8 pt between them: what the icon and the color pickers of the popovers are made of.
    private static let tile: CGFloat = 30, gap: CGFloat = 8, columns = 8
    static let gridWidth = CGFloat(columns) * tile + CGFloat(columns - 1) * gap
    /// One width for every control of the form, the selects' own, so the fields, the pop-ups and the box end on the same line.
    static let controlWidth = settingsSelectWidth

    private var problems: [String: String] { draftProblems(draft, harness: harness) }

    private var canSave: Bool { problems.isEmpty && draft != saved }

    var body: some View {
        // a Group and not a stack: the groups are sections of the page's form
        Group {
            if inFile == false {
                // never a blank form that would write over an account it did not read
                SettingsGroup(title: "") {
                    Label(Copy.providersNotInFile(account: account.title), icon: .warningFilled).scaledFont(12).foregroundStyle(.orange)
                }
            } else {
                SettingsGroup(title: Copy.providersGroupName()) {
                    field(Copy.providersDisplayName(), "displayName", Copy.providersDisplayNameDetail(account: account.name), first: true) {
                        TextField("", text: $draft.displayName, prompt: Text(account.name)).accessibilityLabel(Copy.providersDisplayName()).settingsField(width: Self.controlWidth)
                    }
                    if store.identityEditable {
                        field(Copy.providersLabel(), "label", Copy.providersLabelDetail()) {
                            TextField("", text: $draft.label, prompt: Text(account.name)).accessibilityLabel(Copy.providersLabel()).settingsField(width: Self.controlWidth)
                        }
                        field(Copy.providersIcon(), "icon", Copy.providersIconDetail()) { pickerButton(.icon) }
                        field(Copy.providersColor(), "color", Copy.providersColorDetail()) { pickerButton(.color) }
                    } else {
                        // the installed carrier would refuse the whole file with these keys in it, so they are not offered until it is updated
                        SettingsTabRow(title: Copy.providersIdentityTitle(), detail: Copy.providersIdentityOld(), roomy: true) {
                            Glyph(.refresh).foregroundStyle(.secondary).accessibilityHidden(true)
                        }
                    }
                }
                if store.defaultsEditable { defaultsGroup }
                SettingsGroup(title: Copy.providersGroupRuns()) {
                    field(Copy.providersBinaryPath(), "command", Copy.providersBinaryDetail(harness: harness), first: true) {
                        TextField("", text: $draft.command, prompt: Text(Copy.providersBinaryPlaceholder(harness: harness))).accessibilityLabel(Copy.providersBinaryPath()).settingsField(width: Self.controlWidth)
                    }
                    if harness != "agy" {
                        field(Copy.providersConfigFolder(), "configDir", Copy.providersConfigFolderDetail(variable: harness == "claude" ? "CLAUDE_CONFIG_DIR" : "CODEX_HOME"), hint: Copy.providersConfigFolderHint()) {
                            TextField("", text: $draft.configDir, prompt: Text(Copy.providersConfigFolderPlaceholder(harness: harness))).accessibilityLabel(Copy.providersConfigFolder()).settingsField(width: Self.controlWidth)
                        }
                    }
                }
                if harness != "agy" {
                    SettingsGroup(title: Copy.providersGroupAdvanced()) {
                        field(Copy.providersAutoCompact(), "autoCompact", Copy.providersAutoCompactDetail(), first: true) {
                            // the steps are ours; a value already in the file that is not one of them stays in the list, so opening the editor never changes it
                            let steps = (harness == "claude" ? ["auto"] : []) + ["100000", "200000", "400000", "600000", "800000", "1000000"]
                            let values = [""] + (draft.autoCompact.isEmpty || steps.contains(draft.autoCompact) ? steps : steps + [draft.autoCompact])
                            SelectMenu(
                                items: values.map { $0.isEmpty ? Copy.providersUseDefault() : Int($0).map { $0.formatted() } ?? $0 },
                                selection: Binding(get: { values.firstIndex(of: draft.autoCompact) ?? 0 }, set: { draft.autoCompact = values[$0] })
                            )
                            .accessibilityLabel(Copy.providersAutoCompact())
                        }
                        field(Copy.providersLaunchArgs(), "launchArgs", Copy.providersLaunchArgsDetail()) {
                            TextEditor(text: $draft.launchArgs).scaledFont(11.5, design: .monospaced)
                                .scrollContentBackground(.hidden).padding(Tokens.Space.s4)
                                .background(RoundedRectangle(cornerRadius: Tokens.Radius.small).fill(Color.secondary.opacity(0.12)))
                                // the size goes last, around the padding, so the row grows with the box and the box does not spill over its neighbours
                                .frame(width: Self.controlWidth, height: 70)
                        }
                        if harness == "claude" {
                            field(Copy.providersCompactIdle(), "idleCompaction", Copy.providersCompactIdleDetail()) {
                                let cases = IdleCompaction.allCases.filter { $0 != .always || draft.idle == .always }
                                SelectMenu(
                                    items: cases.map { $0.title() },
                                    selection: Binding(get: { cases.firstIndex(of: draft.idle) ?? 0 }, set: { draft.idle = cases[$0] })
                                )
                                .accessibilityLabel(Copy.providersCompactIdle())
                            }
                        }
                    }
                }
                if let problem = store.editProblem { SettingsGroup(title: "") { ProblemLine(text: problem) } }
                if problems["configDir"] == nil, draft.configDir != saved.configDir, let note = store.sharedFolderNote(configDir: draft.configDir, harness: harness, except: account.name) {
                    SettingsGroup(title: "") { Label(note, icon: .info).scaledFont(11).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
                }
                SettingsGroup(title: "") {
                    SettingsTabRow(title: Copy.providersRemoveTitle(), detail: Copy.providersRemoveDetail(account: account.name), first: true) {
                        Button(role: .destructive) { confirmingRemove = true } label: { Text(Copy.providersRemoveButton()) }
                            .buttonStyle(SecondaryCapsuleButtonStyle())
                    }
                }
            }
        }
        // the system's writing tools have nothing to do with a path or an argument, and their button sits on the arguments box
        .writingToolsBehavior(.disabled)
        .onAppear(perform: publish)
        .onChange(of: draft) { publish() }
        .onChange(of: saved) { publish() }
        .onDisappear { saver?.clear(owner) }
        // the ellipsis of Remove… is this question: there is no undoing a removal
        .alert(Copy.providersRemoveAlert(account: account.title), isPresented: $confirmingRemove) {
            Button(Copy.providersCancel(), role: .cancel) {}
            Button(Copy.providersRemove(), role: .destructive) {
                Task { if await store.remove(name: account.name) { ProviderIdentityStore.shared.reload(); close() } }
            }
        } message: {
            Text(Copy.providersRemoveMessage())
        }
    }

    /// The model and the reasoning level a chat on this account starts with, from what a chat agent on it offers.
    private var defaultsGroup: some View {
        let catalog = ReferenceCatalog.shared
        let agent = catalog.agents.first { ($0.account ?? $0.name) == account.name }?.name
        let tuning = agent.flatMap { name in catalog.offers[name].map { AgentTuning(offer: $0, reference: .agent(name, token: "", model: draft.model.isEmpty ? nil : draft.model)) } }
        return SettingsGroup(title: Copy.providersGroupDefaults()) {
            field(Copy.providersDefaultModel(), "model", Copy.providersDefaultModelDetail(), first: true) {
                defaultMenu(Copy.providersDefaultModel(), tuning?.models ?? [], value: Binding(get: { draft.model }, set: {
                    draft.model = $0
                    // a level belongs to a model
                    draft.effort = ""
                }))
            }
            if harness != "agy" {
                field(Copy.providersDefaultEffort(), "effort", Copy.providersDefaultEffortDetail()) {
                    defaultMenu(Copy.providersDefaultEffort(), tuning?.efforts ?? [], value: $draft.effort)
                }
            }
        }
        .task {
            await catalog.load()
            if let name = catalog.agents.first(where: { ($0.account ?? $0.name) == account.name })?.name { await catalog.loadOffer(name) }
        }
    }

    /// "Use default" and then what the account offers; a value of the file that is not listed stays, so opening the editor never changes it.
    private func defaultMenu(_ title: String, _ offered: [ChatOption.Value], value: Binding<String>) -> some View {
        let listed = offered.map(\.id).filter { $0 != "default" }
        let values = [""] + (value.wrappedValue.isEmpty || listed.contains(value.wrappedValue) ? listed : listed + [value.wrappedValue])
        return SelectMenu(
            items: values.map { id in id.isEmpty ? Copy.providersUseDefault() : offered.first { $0.id == id }?.label ?? id },
            selection: Binding(get: { values.firstIndex(of: value.wrappedValue) ?? 0 }, set: { value.wrappedValue = values[$0] })
        )
        .accessibilityLabel(title)
    }

    /// Save is the toolbar's: on while something changed and nothing is wrong, and it writes what the fields hold now.
    private func publish() {
        guard inFile else { return saver?.clear(owner) ?? () }
        let draft = draft
        saver?.set(owner, title: Copy.providersSave(), icon: .check, enabled: canSave) {
            Task { if await store.save(name: account.name, draft: draft) { ProviderIdentityStore.shared.reload(); close() } }
        }
    }

    /// The icon or the color as it is now and a button that opens its choices in a popover, so the form is not three screens tall.
    private func pickerButton(_ kind: Picking) -> some View {
        HStack(spacing: Tokens.Space.s10) {
            if kind == .icon {
                iconGlyph(draft.icon).foregroundStyle(draft.color?.color ?? Color.primary).frame(width: 28, height: 28)
                    .background(RoundedRectangle(cornerRadius: Tokens.Radius.control).fill(Color.secondary.opacity(0.12)))
            } else if let color = draft.color {
                Circle().fill(color.color).frame(width: 18, height: 18)
            } else {
                Circle().strokeBorder(Color.secondary, lineWidth: 1.5).frame(width: 18, height: 18)
            }
            Button(Copy.providersChange()) { picking = kind }.buttonStyle(SecondaryCapsuleButtonStyle())
                .accessibilityLabel(kind == .icon ? Copy.providersChangeIcon() : Copy.providersChangeColor())
                .accessibilityValue(kind == .icon ? iconName(draft.icon) : draft.color?.title() ?? Copy.providersColorName(which: .none))
                .popover(isPresented: Binding(get: { picking == kind }, set: { if $0 == false { picking = nil } }), arrowEdge: .bottom) {
                    Group { if kind == .icon { iconPicker } else { colorPicker } }.padding(Tokens.Space.s14)
                }
        }
    }

    private var grid: [GridItem] { Array(repeating: GridItem(.fixed(Self.tile), spacing: Self.gap), count: Self.columns) }

    /// The tool's own mark, then each glyph and the first letter, in the color chosen below so the choice is seen as it will look.
    private var iconPicker: some View {
        let choices: [AccountIcon?] = [nil] + AccountIcon.offered(palette: store.paletteEditable) + stored(draft.icon, in: AccountIcon.offered(palette: store.paletteEditable))
        let tint = draft.color?.color ?? Color.primary
        return LazyVGrid(columns: grid, alignment: .leading, spacing: Self.gap) {
            ForEach(choices, id: \.self) { choice in
                let on = draft.icon == choice
                Button { draft.icon = choice } label: {
                    iconGlyph(choice).foregroundStyle(tint).frame(width: Self.tile, height: Self.tile)
                        .background(RoundedRectangle(cornerRadius: Tokens.Radius.control).fill(Color.secondary.opacity(0.12)))
                        .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.control).strokeBorder(.tint, lineWidth: on ? 2 : 0))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(iconName(choice)).accessibilityLabel(iconName(choice)).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .frame(width: Self.gridWidth, alignment: .leading)
    }

    /// A value already in the file that this host does not offer (a later icon with an older host) stays on the list, so opening the editor never changes it.
    private func stored<Value: Equatable>(_ value: Value?, in offered: [Value]) -> [Value?] {
        guard let value, offered.contains(value) == false else { return [] }
        return [value]
    }

    @ViewBuilder private func iconGlyph(_ choice: AccountIcon?) -> some View {
        if let symbol = choice?.symbol {
            Image(systemName: symbol).scaledFont(15, weight: .medium)
        } else if choice == .letter {
            Text(String(account.name.prefix(1)).uppercased()).scaledFont(13, weight: .bold)
        } else {
            ProviderMark(name: providerIconName(harness: harness), size: 16)
        }
    }

    private func iconName(_ choice: AccountIcon?) -> String {
        switch choice {
        case nil: Copy.providersToolMark()
        case let named?: named.title()
        }
    }

    private var colorPicker: some View {
        let choices: [AccountColor?] = [nil] + AccountColor.offered(palette: store.paletteEditable) + stored(draft.color, in: AccountColor.offered(palette: store.paletteEditable))
        return LazyVGrid(columns: grid, alignment: .leading, spacing: Self.gap) {
            ForEach(choices, id: \.self) { swatch($0) }
        }
        .frame(width: Self.gridWidth, alignment: .leading)
    }

    private func swatch(_ choice: AccountColor?) -> some View {
        let on = draft.color == choice
        let name = choice?.title() ?? Copy.providersColorName(which: .none)
        return Button { draft.color = choice } label: {
            Group {
                if let choice {
                    Circle().fill(choice.color)
                } else {
                    Circle().strokeBorder(Color.secondary, lineWidth: 1.5).overlay(Glyph(.ban, size: 9).foregroundStyle(.secondary))
                }
            }
            .frame(width: 20, height: 20).padding(Tokens.Space.s5)
            .overlay(Circle().strokeBorder(Color.primary, lineWidth: 2).opacity(on ? 1 : 0))
            .frame(width: Self.tile, height: Self.tile)
        }
        .buttonStyle(.plain).help(name).accessibilityLabel(name).accessibilityAddTraits(on ? .isSelected : [])
    }

    private func field<Control: View>(
        _ title: String, _ key: String, _ detail: String, hint: String? = nil, first: Bool = false, @ViewBuilder control: () -> Control
    ) -> some View {
        SettingsTabRow(title: title, detail: [detail, hint].compactMap { $0 }.joined(separator: ". "), first: first, roomy: true, problem: problems[key]) { control() }
            .accessibilityElement(children: .contain)
    }
}

/// Add account: a name and a config folder, for Claude Code or Codex. A screen of the page like the editor: Add is the toolbar's.
struct AddAccountForm: View {
    let harness: String
    let store: ProvidersStore
    let close: () -> Void
    @Environment(\.settingsSave) private var saver
    @State private var owner = UUID()
    @State private var name = ""
    @State private var folder = ""

    private var problem: String? {
        if name.isEmpty == false, let wrong = nameProblem(name) { return wrong }
        var draft = AccountDraft()
        draft.configDir = folder
        return draftProblems(draft, harness: harness)["configDir"]
    }

    var body: some View {
        Group {
            SettingsGroup(title: Copy.providersAddAccount()) {
                SettingsTabRow(title: Copy.providersAddName(), detail: Copy.providersAddNameDetail(), first: true) {
                    TextField("", text: $name, prompt: Text(Copy.providersAddNamePlaceholder(harness: harness))).accessibilityLabel(Copy.providersAddName()).settingsField(width: AccountEditor.controlWidth)
                }
                SettingsTabRow(
                    title: Copy.providersConfigFolder(),
                    detail: Copy.providersAddFolderDetail(variable: harness == "claude" ? "CLAUDE_CONFIG_DIR" : "CODEX_HOME")
                ) {
                    TextField("", text: $folder, prompt: Text(Copy.providersConfigFolderPlaceholder(harness: harness))).accessibilityLabel(Copy.providersConfigFolder()).settingsField(width: AccountEditor.controlWidth)
                }
            }
            if let message = problem ?? store.editProblem { SettingsGroup(title: "") { ProblemLine(text: message) } }
            if let note = store.sharedFolderNote(configDir: folder, harness: harness) {
                SettingsGroup(title: "") { Label(note, icon: .info).scaledFont(11).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            }
        }
        .writingToolsBehavior(.disabled)
        .onAppear(perform: publish)
        .onChange(of: name) { publish() }
        .onChange(of: folder) { publish() }
        .onDisappear { saver?.clear(owner) }
    }

    private func publish() {
        let (name, folder) = (name, folder)
        saver?.set(owner, title: Copy.providersAdd(), icon: .plus, enabled: name.isEmpty == false && problem == nil) {
            Task { if await store.addAccount(name: name, harness: harness, configDir: folder) { close() } }
        }
    }
}
