import CarrierCore
import CarrierUI
import SwiftUI

/// The last step: what was chosen, a mark and a line for each, and what Fleet still lacks to start (the file is made all the same).
struct FleetSummaryStep: View {
    let facts: FleetFacts
    let draft: FleetDraft
    let nav: FleetNav

    var body: some View {
        FleetStepFrame(icon: .send, title: Copy.fleetSetupSummaryTitle(), lead: draft.summaryLead(facts), nav: nav) {
            SettingsGroup(title: "") {
                ForEach(Array(draft.summary(facts).enumerated()), id: \.element.id) { index, row in
                    SettingsTabRow(title: row.title, detail: row.detail, first: index == 0, wrapsDetail: true, leading: AnyView(OnboardingTile { mark(row.ready) })) { EmptyView() }
                }
            }
        }
    }

    /// A tick when it is in order and an empty circle when it is not: the line says the same in words.
    private func mark(_ ready: Bool) -> some View {
        Glyph(ready ? .checkCircleFilled : .circle, size: 15).foregroundStyle(ready ? Color.green : .secondary)
    }
}
