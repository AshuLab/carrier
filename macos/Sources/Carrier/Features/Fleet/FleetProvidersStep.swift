import CarrierCore
import CarrierUI
import SwiftUI

/// Step 3 (2 with Me): the account that runs each role. With no account signed in the step says so, sends to Providers and waits; the Lead reviewer's switch is here in Me mode, where the identities step is not.
struct FleetProvidersStep: View {
    let facts: FleetFacts
    @Binding var draft: FleetDraft
    let nav: FleetNav
    let looking: Bool
    let checkAgain: () -> Void
    let openProviders: () -> Void

    private var lead: String {
        switch facts.accounts.count {
        case 0: Copy.fleetSetupProviderLeadNone()
        case 1: Copy.fleetSetupProviderLeadOne()
        default: Copy.fleetSetupProviderLead()
        }
    }

    var body: some View {
        FleetStepFrame(icon: .cpu, title: Copy.fleetSetupProviderTitle(), lead: lead, tip: facts.accounts.isEmpty ? nil : Copy.fleetTipStarts(), nav: nav) {
            if facts.accounts.isEmpty { none } else { roles }
        }
    }

    private var none: some View {
        SettingsGroup(title: "") {
            SettingsTabRow(
                title: Copy.fleetSetupProviderNoneTitle(), detail: Copy.fleetSetupProviderNoneDetail(), first: true, leading: AnyView(OnboardingTile { Glyph(.warningFilled, size: 15).foregroundStyle(.orange) })
            ) {
                HStack(spacing: Tokens.Space.s8) {
                    Button(action: openProviders) { Text(Copy.fleetSetupOpenProviders()).lineLimit(1) }
                    CheckAgainButton(checking: looking, action: checkAgain)
                }
            }
        }
    }

    private var roles: some View {
        let options = facts.accounts.map { (value: $0.name, title: $0.title) }
        return SettingsGroup(title: "") {
            row(Copy.fleetSetupRoleAuthor(), detail(Copy.fleetSetupRoleAuthorDetail(), draft.idAuthor), account: $draft.authorAccount, options: options, first: true)
            row(Copy.fleetSetupRoleReviewer(), detail(Copy.fleetSetupRoleReviewerDetail(), draft.idReviewer), account: $draft.reviewerAccount, options: options)
            // with Bots the switch is on the identities step, where the Lead reviewer's identity is chosen
            if draft.mode == .me { FleetLeadSwitch(lead: $draft.lead) }
            if draft.lead { row(Copy.fleetSetupLeadTitle(), detail(Copy.fleetSetupLeadDetail(), draft.idLead), account: $draft.leadAccount, options: options) }
        }
    }

    /// With Bots the line says who the role posts as; with Me it says what the role does.
    private func detail(_ does: String, _ identity: FleetIdentity) -> String { draft.mode == .bots ? Copy.fleetSetupPostsAs(identity: facts.name(of: identity)) : does }

    private func row(_ title: String, _ detail: String, account: Binding<String?>, options: [(value: String, title: String)], first: Bool = false) -> some View {
        let harness = facts.accounts.first { $0.name == account.wrappedValue }?.harness ?? facts.accounts.first?.harness ?? ""
        return SettingsTabRow(title: title, detail: detail, first: first, leading: AnyView(OnboardingTile { ProviderMark(name: harness, size: 17) })) {
            ChoicePopUp(label: title, options: options, selection: Binding(get: { account.wrappedValue ?? options[0].value }, set: { account.wrappedValue = $0 }))
        }
    }
}

/// The Lead reviewer's switch: an optional last review.
struct FleetLeadSwitch: View {
    @Binding var lead: Bool

    var body: some View {
        SettingsTabRow(title: Copy.fleetSetupLeadSwitch(), detail: Copy.fleetSetupLeadSwitchDetail(), titleAccessory: AnyView(InfoTip(text: Copy.fleetTipLead()))) {
            Toggle(Copy.fleetSetupLeadSwitch(), isOn: $lead).labelsHidden().toggleStyle(.switch)
        }
    }
}
