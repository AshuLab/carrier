import CarrierCore
import CarrierUI
import SwiftUI

/// How much an agent can do in a new session. Nothing is marked until the person chooses, unless the host already has it, and one of them is recommended.
struct OnboardingAccessStep: View {
    let choices: OnboardingChoices
    let back: () -> Void
    let next: () -> Void

    var body: some View {
        VStack(spacing: Tokens.Space.none) {
            OnboardingIcon(size: 56).onboardingRise(0)
            OnboardingHeading(title: Copy.onboardingAccessTitle(), lead: Copy.onboardingAccessLead()).padding(.top, Tokens.Space.s16).onboardingRise(1)
            VStack(spacing: Tokens.Space.s8) {
                ForEach(choices.accesses, id: \.self) { access in
                    FleetChoiceCard(
                        title: shortChoiceLabel(option: "permissionMode", value: access, label: access), detail: choiceDetail(option: "permissionMode", value: access) ?? "",
                        badge: access == "free" ? Copy.onboardingAccessRecommended() : nil, minHeight: 58, selected: choices.access == access
                    ) { choices.access = access }
                }
                Text(Copy.onboardingAccessNote()).scaledFont(11.5).foregroundStyle(.secondary).padding(.top, Tokens.Space.s4)
                if let problem = choices.problem { ProblemLine(text: problem) }
            }
            .accessibilityElement(children: .contain).accessibilityLabel(Copy.onboardingAccessTitle())
            .padding(.top, Tokens.Space.s16).onboardingRise(2)
            OnboardingNav(blocked: choices.access == nil || choices.isSaving, back: back) { Task { if await choices.saveAccess() { next() } } }
                .padding(.top, Tokens.Space.s22).onboardingRise(3)
        }
        .task { await choices.load() }
    }
}
