import CarrierCore
import CarrierUI
import SwiftUI

/// Step 1: the app's icon, what the guide is, Continue and a way out.
struct OnboardingWelcomeStep: View {
    let next: () -> Void
    let skip: () -> Void
    @Environment(\.pieceTheme) private var theme

    var body: some View {
        VStack(spacing: Tokens.Space.none) {
            OnboardingIcon(size: 96).onboardingRise(0)
            OnboardingHeading(title: Copy.onboardingWelcomeTitle(), lead: Copy.onboardingWelcomeLead(), large: true)
                .padding(.top, Tokens.Space.s18).onboardingRise(1)
            VStack(spacing: Tokens.Space.s12) {
                OnboardingMainButton(title: Copy.onboardingContinue(), icon: .arrowRight, action: next)
                Button(Copy.onboardingSkip(), action: skip).buttonStyle(CarrierButtonStyle(.ghost, tint: theme.accent))
            }
            .padding(.top, Tokens.Space.s24).onboardingRise(2)
        }
    }
}
