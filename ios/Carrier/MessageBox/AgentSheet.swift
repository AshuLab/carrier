import CarrierCore
import CarrierUI
import SwiftUI

/// What runs a message, as a sheet: the server's agents as tabs (one it did not find is dimmed with why), that agent's models, its reasoning and what it may do, from the careful (green) to the free (red). The lists are what the agent says it
/// offers (`options`); the sheet draws whatever comes and keeps none of its own. A choice applies to the next message. The new session's draft and the chat's session both open it: what is chosen goes through `chooseAgent` and `choose`.
struct AgentSheet: View {
    let tabs: [AgentTab]
    let agent: String
    let options: [ChatOption]
    /// What stands where the lists would while the agent has listed none.
    let emptyNote: String
    /// The agent cannot change now (a session that is answering): the other tabs are off.
    var locked = false
    let chooseAgent: (String) -> Void
    let choose: (String, String) -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let menu = composerMenu(options)
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Space.s16) {
                agentTabs
                if menu.models.isEmpty {
                    Text(emptyNote).scaledFont(14).foregroundStyle(.secondary).frame(maxWidth: .infinity).multilineTextAlignment(.center).padding(Tokens.Space.s20)
                } else {
                    section(Copy.phoneAgentModel(), icon: .sparkles) { models(menu.models) }
                    if let reasoning = menu.reasoning {
                        scale(reasoning, icon: .brain, risk: false)
                    } else {
                        section(Copy.chatComposerReasoning(), icon: .brain) { Text(Copy.chatComposerNoLevels()).scaledFont(13).foregroundStyle(.secondary) }
                    }
                    ForEach(menu.access) { scale($0, icon: .shieldCheck, risk: true) }
                }
            }
            .padding(Tokens.Space.s16)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    // MARK: agents

    private var agentTabs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Tokens.Space.s8) {
                ForEach(tabs) { tab in
                    let on = tab.name == agent
                    let enabled = tab.available && (locked == false || on)
                    Button { if on == false { chooseAgent(tab.name) } } label: {
                        HStack(spacing: Tokens.Space.s6) {
                            ProviderMark(name: tab.icon, size: 16)
                            Text(tab.title).scaledFont(14, weight: on ? .semibold : .medium).lineLimit(1)
                            if let note = tab.note { Text(note).scaledFont(11).foregroundStyle(.secondary).lineLimit(1) }
                        }
                        .padding(.horizontal, Tokens.Space.s12).frame(minHeight: 44)
                        .glassSurface(on ? .regular.tint(Color.accentColor.opacity(0.35)).interactive() : .regular.interactive(), flat: on ? Color.accentColor.opacity(0.2) : Color.primary.opacity(0.07), in: Capsule())
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain).disabled(enabled == false).opacity(enabled ? 1 : 0.4)
                    .accessibilityAddTraits(on ? .isSelected : [])
                    .accessibilityHint(tab.note ?? "")
                }
            }
            // the glass of the selected tab is not cut at the edge of the scroll
            .padding(.vertical, Tokens.Space.s2)
        }
    }

    // MARK: models

    private func models(_ models: [OptionRow.Choice]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(models.enumerated()), id: \.element.id) { index, model in
                Button { choose("model", model.id) } label: {
                    HStack(spacing: Tokens.Space.s12) {
                        VStack(alignment: .leading, spacing: Tokens.Space.s1) {
                            Text(model.label).scaledFont(16, weight: .medium)
                            if let line = model.line { Text(line).scaledFont(12).foregroundStyle(.secondary).lineLimit(2) }
                        }
                        Spacer(minLength: Tokens.Space.s8)
                        if model.ticked { Image(systemName: "checkmark").font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.accentColor) }
                    }
                    .padding(.horizontal, Tokens.Space.s14).padding(.vertical, Tokens.Space.s10).frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(model.ticked ? .isSelected : [])
                if index < models.count - 1 { Divider().padding(.leading, Tokens.Space.s14) }
            }
        }
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous))
    }

    // MARK: reasoning and access

    /// A scale of values as segments; `risk` paints the chosen one from green (the careful end) to red (the free one), and the line under says what it lets the agent do.
    private func scale(_ scale: OptionScale, icon: AppIcon, risk: Bool) -> some View {
        let steps = scale.steps
        let shown = steps.indices.contains(scale.index) ? scale.index : 0
        let tint = risk ? riskTint(index: shown, count: steps.count, scheme: scheme == .dark ? .dark : .light) : nil
        return section(scale.title, icon: icon) {
            VStack(alignment: .leading, spacing: Tokens.Space.s8) {
                SegmentedChoice(
                    options: steps.indices.map { (value: $0, title: shortChoiceLabel(option: scale.id, value: steps[$0].id, label: steps[$0].label), icon: nil) },
                    selection: Binding(get: { shown }, set: { if steps.indices.contains($0) { choose(scale.id, steps[$0].id) } }),
                    tint: tint, fills: true
                )
                .accessibilityLabel(scale.title)
                if risk, let line = steps.indices.contains(shown) ? steps[shown].detail ?? steps[shown].label : nil {
                    Text(line).scaledFont(13).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func section<Content: View>(_ title: String, icon: AppIcon, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s8) {
            Label { Text(title) } icon: { Glyph(icon, size: 13) }
                .scaledFont(13, weight: .semibold).foregroundStyle(.secondary).padding(.leading, Tokens.Space.s4)
            content()
        }
    }
}
