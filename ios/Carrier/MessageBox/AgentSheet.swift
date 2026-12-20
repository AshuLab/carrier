import CarrierCore
import CarrierUI
import SwiftUI

/// What runs the next message, as a sheet: the server's agents as tabs (one it did not find is dimmed with why), that agent's models as cards that scroll sideways, and under them the options the agent lists for the chosen model.
/// An option of several values is a row with a native menu, one of two values that are on and off is a switch; the access ones keep their order from the careful to the free and show a dot of that colour beside their value.
/// The lists are what the agent says it offers (`options`); the sheet draws whatever comes and keeps none of its own. A choice applies to the next message and the sheet stays open until Done. The new session's draft and the chat's session both
/// open it: what is chosen goes through `chooseAgent` and `choose`.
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
    @Environment(\.dismiss) private var dismiss
    @ScaledMetric(relativeTo: .body) private var cardWidth: CGFloat = 156
    /// What was chosen and the host has not said yet: the host answers after a moment, and until then a switch would go back and then jump.
    @State private var pending: [String: String] = [:]

    /// A row of the options: the values of a scale in a menu, or a switch.
    private enum Line: Identifiable {
        case menu(OptionScale, risk: Bool)
        case flag(OptionRow)

        var id: String {
            switch self {
            case .menu(let scale, _): scale.id
            case .flag(let row): row.id
            }
        }
    }

    private func pick(_ option: String, _ value: String) {
        pending[option] = value
        choose(option, value)
    }

    var body: some View {
        let menu = composerMenu(options.map { ChatOption(id: $0.id, label: $0.label, values: $0.values, current: pending[$0.id] ?? $0.current) })
        let lines = (menu.reasoning.map { [Line.menu($0, risk: false)] } ?? []) + menu.access.map { .menu($0, risk: true) }
            + menu.others.map { $0.isSwitch ? .flag($0) : .menu(OptionScale(id: $0.id, title: $0.label, steps: $0.choices), risk: false) }
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Space.s20) {
                    agentTabs
                    if menu.models.isEmpty {
                        Text(emptyNote).scaledFont(14).foregroundStyle(.secondary).frame(maxWidth: .infinity).multilineTextAlignment(.center).padding(Tokens.Space.s20)
                    } else {
                        models(menu.models)
                        if lines.isEmpty == false { optionList(lines) }
                    }
                }
                .padding(.vertical, Tokens.Space.s16)
            }
            .navigationTitle(Copy.phoneAgentTitle())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(Copy.phoneAgentDone()) { dismiss() } } }
        }
        .onChange(of: options) { pending = [:] }
        // dropped after two seconds, so a choice the host refused shows what it kept
        .task(id: pending) {
            guard pending.isEmpty == false else { return }
            try? await Task.sleep(for: .seconds(2))
            pending = [:]
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    // MARK: agents

    private var agentTabs: some View {
        ScrollViewReader { proxy in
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
                        .id(tab.name)
                    }
                }
                // the glass of the selected tab is not cut at the edge of the scroll
                .padding(.vertical, Tokens.Space.s2)
            }
            // the first tab lines up with the rest of the sheet and the row slides under the edge, so the next one shows
            .contentMargins(.horizontal, Tokens.Space.s16, for: .scrollContent)
            .onAppear { proxy.scrollTo(agent, anchor: .center) }
        }
    }

    // MARK: models

    private func models(_ models: [OptionRow.Choice]) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s8) {
            header(Copy.phoneAgentModel())
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: Tokens.Space.s8) {
                        ForEach(models) { model in
                            Button { pick("model", model.id) } label: {
                                VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                                    Text(model.label).scaledFont(15, weight: .semibold).lineLimit(2)
                                    if let line = model.line { Text(line).scaledFont(12).foregroundStyle(.secondary).lineLimit(3).multilineTextAlignment(.leading) }
                                }
                                .padding(Tokens.Space.s12)
                                .frame(width: min(cardWidth, 260), alignment: .topLeading).frame(maxHeight: .infinity, alignment: .topLeading)
                                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous))
                                .overlay { RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous).strokeBorder(model.ticked ? Color.accentColor : .clear, lineWidth: 2) }
                                .contentShape(RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(model.ticked ? .isSelected : [])
                            .id(model.id)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    // the outline of the chosen card is not cut at the edge of the scroll
                    .padding(.vertical, Tokens.Space.s2)
                }
                // the next card peeks at the edge when they overflow
                .contentMargins(.horizontal, Tokens.Space.s16, for: .scrollContent)
                .onAppear { if let on = models.first(where: \.ticked) { proxy.scrollTo(on.id, anchor: .center) } }
            }
        }
    }

    // MARK: options

    private func optionList(_ lines: [Line]) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s8) {
            header(Copy.phoneAgentOptions())
            VStack(spacing: 0) {
                ForEach(Array(lines.enumerated()), id: \.element.id) { index, line in
                    switch line {
                    case .menu(let scale, let risk): menuRow(scale, risk: risk)
                    case .flag(let row): flagRow(row)
                    }
                    if index < lines.count - 1 { Divider().padding(.leading, Tokens.Space.s14) }
                }
            }
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous))
            .padding(.horizontal, Tokens.Space.s16)
        }
    }

    /// The label at the left, and at the right the current value (with the colour of its risk for the access ones) that opens the menu of the values.
    private func menuRow(_ scale: OptionScale, risk: Bool) -> some View {
        let steps = scale.steps
        let current = scale.current ?? steps.first
        // the short word of an access value ("Ask") stands where the full line would not fit beside the label
        let value = current.map { risk ? shortChoiceLabel(option: scale.id, value: $0.id, label: $0.label) : $0.label } ?? ""
        return Menu {
            ForEach(steps) { step in
                Button(role: risk && isFreest(option: scale.id, value: step.id) ? .destructive : nil) { pick(scale.id, step.id) } label: {
                    Text(step.label)
                    if let detail = step.detail { Text(detail) }
                    if step.ticked { Image(systemName: "checkmark") }
                }
            }
        } label: {
            HStack(spacing: Tokens.Space.s6) {
                Text(scale.title).scaledFont(16).foregroundStyle(.primary)
                Spacer(minLength: Tokens.Space.s8)
                if risk, steps.isEmpty == false {
                    Circle().fill(Color(riskTint(index: scale.index, count: steps.count, scheme: scheme == .dark ? .dark : .light))).frame(width: 8, height: 8).accessibilityHidden(true)
                }
                Text(value).scaledFont(16).foregroundStyle(.secondary).lineLimit(1)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 12, weight: .semibold)).foregroundStyle(.tertiary).accessibilityHidden(true)
            }
            .padding(.horizontal, Tokens.Space.s14).padding(.vertical, Tokens.Space.s8).frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        // a menu's label takes the tint; plain keeps the colours drawn here
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(scale.title).accessibilityValue(value)
    }

    private func flagRow(_ row: OptionRow) -> some View {
        Toggle(isOn: Binding(get: { row.isOn }, set: { _ in if let flipped = row.flipped { pick(row.id, flipped.id) } })) {
            Text(row.label).scaledFont(16)
        }
        .padding(.horizontal, Tokens.Space.s14).padding(.vertical, Tokens.Space.s8).frame(minHeight: 48)
    }

    private func header(_ title: String) -> some View {
        Text(title).scaledFont(13, weight: .semibold).foregroundStyle(.secondary).padding(.horizontal, Tokens.Space.s20)
    }
}
