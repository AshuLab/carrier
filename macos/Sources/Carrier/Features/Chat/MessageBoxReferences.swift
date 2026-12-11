import CarrierCore
import CarrierUI
import SwiftUI

/// A row of the `@` list.
enum ReferenceRow: Identifiable {
    case session(SessionChoice)
    case agent(ChatAgent)

    var id: String {
        switch self {
        case .session(let session): session.id
        case .agent(let agent): agent.name
        }
    }
}

extension MessageBox {
    /// The `@` word under the caret; nil in a box that takes no references, and during a walk through the messages sent.
    var typedReference: ReferenceWord? {
        guard picked != nil, walk.walking == false, let word = referenceWord(in: text, cursor: cursor) else { return nil }
        // a word that is already a picked tag has nothing left to pick
        let taken = referenceSpans(in: text, among: picked?.wrappedValue ?? []).contains { NSIntersectionRange($0.range, word.range).length > 0 }
        return taken ? nil : word
    }

    /// What that word leads to: the agents that can take the work, then the sessions of this repository, then the others.
    var referenceRows: [ReferenceRow] {
        guard catalog.available, let word = typedReference, closedWord != word else { return [] }
        return agentChoices(catalog.agents, query: word.query).map(ReferenceRow.agent)
            + sessionChoices(catalog.sessions, current: sessionId, folder: folder, query: word.query).prefix(50).map(ReferenceRow.session)
    }

    var referenceList: some View {
        let rows = Array(referenceRows.enumerated())
        let sections: [(title: String, rows: [(offset: Int, element: ReferenceRow)])] = [
            (Copy.chatReferenceAgents(), rows.filter { if case .agent = $0.element { true } else { false } }),
            (Copy.chatReferenceSessions(), rows.filter { if case .session = $0.element { true } else { false } }),
        ].filter { $0.rows.isEmpty == false }
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Tokens.Space.s2) {
                    ForEach(sections, id: \.title) { section in
                        PanelTitle(text: section.title).padding(.horizontal, Tokens.Space.s10).padding(.vertical, Tokens.Space.s6)
                        ForEach(section.rows, id: \.element.id) { index, row in referenceRow(row, marked: index == highlighted) }
                    }
                }
                .padding(.bottom, Tokens.Space.s2)
            }
            .frame(maxHeight: 280).fixedSize(horizontal: false, vertical: true)
            .onChange(of: highlighted) { _, index in
                if rows.indices.contains(index) { proxy.scrollTo(rows[index].element.id) }
            }
        }
        .padding(.horizontal, -Tokens.Space.s8)
    }

    private func stateWords(_ state: ChatSession.State) -> String? {
        switch state {
        case .working: Copy.chatReachWorking()
        case .waitingApproval: Copy.chatReachWaiting()
        case .preparing: Copy.chatReachPreparing()
        case .idle: nil
        }
    }

    private func referenceRow(_ row: ReferenceRow, marked: Bool) -> some View {
        HoverRow(action: { take(row) }, fill: marked ? Color.primary.opacity(0.1) : nil) { _ in
            HStack(spacing: Tokens.Space.s10) {
                switch row {
                case .session(let session):
                    Glyph(.message, size: 13).foregroundStyle(.tint)
                        .frame(width: 32, height: 32)
                        .background(RoundedRectangle(cornerRadius: Tokens.Radius.tile).fill(.tint.opacity(marked ? 0.24 : 0.14)))
                        // its state in the corner; nothing for one that is idle
                        .overlay(alignment: .bottomTrailing) {
                            if session.state != .idle { Circle().fill(session.state == .waitingApproval ? Color.orange : Color.green).frame(width: 8, height: 8) }
                        }
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: Tokens.Space.s3) {
                        Text(session.title).scaledFont(13, weight: .medium).lineLimit(1)
                        // the state in words too, so the dot is not the only way to tell
                        Text(([stateWords(session.state)].compactMap { $0 } + ["\(session.repository)", session.shortId, agoText(session.lastActiveAt, now: Int(Date().timeIntervalSince1970 * 1000))]).joined(separator: " · "))
                            .scaledFont(12).foregroundStyle(.secondary).lineLimit(1)
                    }
                case .agent(let agent):
                    AccountMark(account: agent.name, size: 16)
                        .frame(width: 32, height: 32)
                        .background(RoundedRectangle(cornerRadius: Tokens.Radius.tile).fill(Color.primary.opacity(marked ? 0.14 : 0.08)))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: Tokens.Space.s3) {
                        Text("\(Text("@").foregroundStyle(.secondary))\(Text(agent.name))").scaledFont(13, weight: .medium).lineLimit(1)
                        Text(agent.harness.capitalized).scaledFont(12).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                Spacer(minLength: 8)
            }
            .padding(.horizontal, Tokens.Space.s10).padding(.vertical, Tokens.Space.s8)
        }
        .id(row.id)
    }

    /// A chosen row becomes a tag in place of the word being typed. An agent's tag always starts on its account's defaults, never on what was picked before.
    func take(_ row: ReferenceRow) {
        guard let word = typedReference, let picked else { return }
        let reference: MessageReference
        switch row {
        case .session(let session):
            reference = .session(session.id, token: referenceToken(name: session.title, target: session.id, among: picked.wrappedValue))
        case .agent(let agent):
            reference = .agent(agent.name, token: referenceToken(name: agent.name, target: agent.name, among: picked.wrappedValue))
            Task { await catalog.loadOffer(agent.name) }
        }
        picked.wrappedValue = picked.wrappedValue.filter { $0.token != reference.token } + [reference]
        let taken = inserting(reference, over: word, in: text)
        text = taken.text
        cursor = taken.cursor
        focus.wrappedValue = true
    }

    /// The panel of an agent's tag: its models and the reasoning levels of the chosen one, for this message only.
    @ViewBuilder func tuningPanel(token: String) -> some View {
        if let picked, let reference = picked.wrappedValue.last(where: { $0.token == token }), let agent = reference.agent {
            ReferenceTuningPanel(offer: catalog.offers[agent], reference: reference) { changed in
                picked.wrappedValue = picked.wrappedValue.map { $0.token == token ? changed : $0 }
            }
            .task { await catalog.loadOffer(agent) }
        }
    }
}

struct ReferenceTuningPanel: View {
    @Environment(\.pieceTheme) private var theme
    let offer: AgentOffer?
    let reference: MessageReference
    let change: (MessageReference) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.none) {
            if let offer {
                let tuning = AgentTuning(offer: offer, reference: reference)
                ScrollView {
                    VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                        ForEach(tuning.models, id: \.id) { model in
                            ModelRow(title: model.label, hint: model.detail, ticked: model.id == tuning.model) {
                                var changed = reference
                                changed.model = model.id
                                // another model starts on its own level
                                changed.effort = nil
                                change(changed)
                            }
                        }
                    }
                    .padding(Tokens.Space.s5)
                }
                .frame(maxHeight: 220).fixedSize(horizontal: false, vertical: true)
                .keepsPanelWidth()
                Divider()
                ChoiceRow(
                    scale: OptionScale(id: "effort", title: Copy.chatComposerReasoning(), steps: tuning.efforts.map { OptionRow.Choice(id: $0.id, label: $0.label, ticked: $0.id == tuning.effort) }),
                    note: tuning.efforts.isEmpty ? Copy.chatReferenceNoEffort() : nil,
                    color: { _, _, scheme in theme.accentRGBA(scheme) }
                ) { index in
                    guard tuning.efforts.indices.contains(index) else { return }
                    var changed = reference
                    changed.model = tuning.model
                    changed.effort = tuning.efforts[index].id
                    change(changed)
                }
            } else {
                Text(Copy.chatPickerLooking()).scaledFont(12).foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(Tokens.Space.s20)
            }
        }
        .modelPanelWidth()
    }
}
