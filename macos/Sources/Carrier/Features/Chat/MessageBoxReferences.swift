import CarrierCore
import CarrierUI
import SwiftUI

extension MessageBox {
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
