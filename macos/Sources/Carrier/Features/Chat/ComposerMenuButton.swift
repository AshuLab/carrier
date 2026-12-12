import CarrierCore
import CarrierUI
import SwiftUI

/// The one button of the message box, at its left: the provider's mark, the model and the reasoning level (and a flag when access is not
/// the careful default). It opens the panel (`ModelPanel.swift`): the providers as tabs, that provider's models, and a row of segments each for
/// the reasoning and the access.
struct ComposerMenuButton: View {
    @Environment(\.pieceTheme) private var theme
    /// The host whose agents the panel lists: the session's host, or the draft's host for a new session (docs/adr/server/0079).
    let host: String
    let providers: [ProviderTab]
    let agent: String
    /// The provider cannot change now (a session that is answering, or one whose host cannot switch): the other tabs are off.
    var locked = false
    let options: [ChatOption]
    /// What the panel says in place of the lists while the provider lists none.
    var emptyNote = Copy.chatComposerEmptyNote()
    /// The agent is answering: the host refuses a change of the reasoning until the turn ends.
    var busy = false
    let chooseAgent: (String) -> Void
    let choose: (String, String) -> Void
    @State private var open = false
    @State private var query = ""
    /// The model just chosen, until the host's list says it too.
    @State private var pendingModel: String?

    private var menu: ComposerMenu { composerMenu(options) }
    private var icon: String { providers.first { $0.name == agent }?.icon ?? ProviderIdentityStore.shared.harness(of: agent, host: host) }
    /// The account's label, said before the model in the pill.
    private var label: String? { ProviderIdentityStore.shared.identity(of: agent, host: host).label }

    var body: some View {
        Button { open.toggle() } label: { pill }
            .buttonStyle(.plain)
            // the panel hangs from a point at the pill's left, not from the pill: the pill grows and shrinks with the model it names
            .background(alignment: .leading) {
                Color.clear.frame(width: 1, height: 28).padding(.leading, Tokens.Space.s20).popover(isPresented: $open, arrowEdge: .top) { panel }
            }
            .help(Copy.chatComposerHelp()).accessibilityLabel(Copy.chatComposerHelp())
            .accessibilityValue([agent, menu.pillModel, menu.pillReasoning, menu.accessFlag].compactMap { $0 }.joined(separator: ", "))
    }

    private var pill: some View {
        HStack(spacing: Tokens.Space.s8) {
            AccountMark(account: agent, host: host, icon: icon)
            // the dot is its own element so it sits the same distance from the word on each side
            HStack(spacing: Tokens.Space.s5) {
                if let label {
                    Text(label).fontWeight(.semibold).lineLimit(1)
                    Text("·").foregroundStyle(.secondary)
                }
                Text(menu.pillModel ?? agent).fontWeight(.medium).lineLimit(1)
                ForEach([menu.pillReasoning, menu.accessFlag].compactMap { $0 }, id: \.self) { part in
                    Text("·").foregroundStyle(.secondary)
                    Text(part).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Glyph(.chevronDown, size: 9).foregroundStyle(.secondary)
        }
        .font(.callout).padding(.horizontal, Tokens.Space.s10).frame(height: 28)
        .glassSurface(.regular.interactive(), flat: Color.primary.opacity(0.08), in: Capsule())
        .contentShape(Capsule())
    }

    // MARK: the panel

    /// With nothing listed yet it is the short note, as tall as it needs.
    @ViewBuilder private var panel: some View {
        if menu.models.isEmpty && menu.access.isEmpty { panelContent.modelPanelWidth() } else { panelContent.modelPanelWidth().frame(height: modelPanelHeight(accessScales: menu.access.count)) }
    }

    private var panelContent: some View {
        VStack(spacing: Tokens.Space.none) {
            AccountTabs(tabs: providers, host: host, shown: agent, locked: locked) { name in if name != agent { chooseAgent(name) } }
            if menu.models.isEmpty {
                Text(emptyNote).scaledFont(12).foregroundStyle(.secondary).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity).padding(Tokens.Space.s20).keepsPanelWidth()
            } else {
                if menu.models.count > modelSearchThreshold {
                    TextField(Copy.chatPickerSearch(), text: $query).settingsField(icon: .search).padding(.horizontal, Tokens.Space.s8).padding(.top, Tokens.Space.s8).keepsPanelWidth()
                }
                models.keepsPanelWidth()
                Divider()
            }
            if let reasoning = menu.reasoning {
                ChoiceRow(scale: reasoning, note: busy ? Copy.chatComposerBusyNote() : nil, color: { _, _, scheme in theme.accentRGBA(scheme) }, commit: commit(reasoning)).disabled(busy)
            } else if menu.models.isEmpty == false {
                ChoiceRow(scale: OptionScale(id: "effort", title: Copy.chatComposerReasoning(), steps: []), note: Copy.chatComposerNoLevels(), color: { _, _, scheme in theme.accentRGBA(scheme) }, commit: { _ in })
            }
            ForEach(menu.access) { scale in
                ChoiceRow(scale: scale, describes: true, color: riskTint, commit: commit(scale))
            }
        }
    }

    private func commit(_ scale: OptionScale) -> (Int) -> Void {
        { index in
            guard scale.steps.indices.contains(index) else { return }
            choose(scale.id, scale.steps[index].id)
        }
    }

    private var models: some View {
        let shown = menu.models.filter { query.isEmpty || $0.label.localizedCaseInsensitiveContains(query) }
        let chosen = pendingModel ?? menu.models.first(where: \.ticked)?.id
        return ScrollViewReader { proxy in ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                ForEach(shown) { model in
                    let ticked = model.id == chosen
                    ModelRow(title: model.label, hint: modelLine(model), ticked: ticked) { pendingModel = model.id; choose("model", model.id) }
                    .id(model.id)
                }
                if shown.isEmpty { Text(Copy.chatComposerNoMatch()).scaledFont(12).foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(Tokens.Space.s14) }
            }
            .padding(Tokens.Space.s5)
        }
        // the chosen model may be down the list: opening the panel brings it into view
        .onAppear { if let chosen { DispatchQueue.main.async { proxy.scrollTo(chosen, anchor: .center) } } }
        }
        .frame(maxHeight: .infinity)
        // what was just chosen shows at once; the host's answer takes a moment, and replaces it
        .task(id: pendingModel) {
            guard pendingModel != nil else { return }
            try? await Task.sleep(for: .seconds(2))
            pendingModel = nil
        }
    }

    /// The model's description, else its exact name when that is not the label said again ("GPT-6-Luna" and "gpt-6-luna" are one thing).
    private func modelLine(_ model: OptionRow.Choice) -> String? {
        if let detail = model.detail { return detail }
        guard let version = model.version, version.lowercased() != model.label.lowercased() else { return nil }
        return version
    }
}
