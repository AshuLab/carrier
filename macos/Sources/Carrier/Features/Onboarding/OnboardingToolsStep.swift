import CarrierCore
import CarrierUI
import SwiftUI

/// Step 3: the agents (one is enough) and the programs Carrier uses, each with its state and, for one that is missing or not signed in, the command that fixes it.
/// Nothing here stops Continue: the last step says what is still missing.
struct OnboardingToolsStep: View {
    let tools: OnboardingTools
    let back: () -> Void
    let next: () -> Void

    var body: some View {
        VStack(spacing: Tokens.Space.none) {
            OnboardingIcon(size: 56).onboardingRise(0)
            OnboardingHeading(title: Copy.onboardingToolsTitle(), lead: Copy.onboardingToolsLead())
                .padding(.top, Tokens.Space.s16).onboardingRise(1)
            VStack(spacing: Tokens.Space.s14) {
                group(Copy.onboardingAgentsGroup(), tools.agents)
                group(Copy.engineGroupPrograms(), tools.programs)
                    .below { HStack { Spacer(); CheckAgainButton(checking: tools.isChecking) { tools.refresh() } } }
            }
            .padding(.top, Tokens.Space.s16).onboardingRise(2)
            OnboardingNav(back: back, next: next).padding(.top, Tokens.Space.s22).onboardingRise(3)
        }
        .buttonStyle(SecondaryCapsuleButtonStyle())
    }

    private func group(_ title: String, _ rows: [OnboardingToolRow]) -> SettingsGroup<some View, EmptyView> {
        SettingsGroup(title: title) {
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in OnboardingToolRowView(row: row, first: index == 0) }
        }
    }
}
