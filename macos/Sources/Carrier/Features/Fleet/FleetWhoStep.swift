import CarrierCore
import CarrierUI
import SwiftUI

/// Step 1: Me or Bots. With Me and no `gh` login on the host, the command that makes one is under the cards, with Check again.
struct FleetWhoStep: View {
    let facts: FleetFacts
    @Binding var draft: FleetDraft
    let nav: FleetNav
    /// Changes the mode: the flow and the draft move together, so the host does it.
    let choose: (FleetMode) -> Void
    let looking: Bool
    let checkAgain: () -> Void

    var body: some View {
        FleetStepFrame(icon: .user, title: Copy.fleetSetupWhoTitle(), lead: Copy.fleetSetupWhoLead(), tip: Copy.fleetTipMebots(), nav: nav) {
            VStack(spacing: Tokens.Space.s10) {
                HStack(alignment: .top, spacing: Tokens.Space.s10) {
                    FleetChoiceCard(
                        title: facts.login.map { Copy.fleetSetupMeTitle(login: $0) } ?? Copy.fleetSetupMeTitleNoLogin(),
                        detail: facts.login == nil ? Copy.fleetSetupMeNeedsLogin() : Copy.fleetSetupMeDetail(), selected: draft.mode == .me
                    ) { choose(.me) }
                    FleetChoiceCard(title: Copy.fleetSetupBotsTitle(), detail: Copy.fleetSetupBotsDetail(), selected: draft.mode == .bots) { choose(.bots) }
                }
                .accessibilityElement(children: .contain).accessibilityLabel(Copy.fleetSetupWhoTitle())
                if draft.mode == .me, facts.login == nil {
                    HStack(spacing: Tokens.Space.s8) {
                        OnboardingCommandLine(name: onboardingToolTitle(.gh), command: "gh auth login", openInTerminal: { _ = try onboardingInTerminal(.gh, .notSignedIn, opener: fleetTerminalOpener()) })
                        CheckAgainButton(checking: looking, action: checkAgain)
                    }
                }
            }
        }
    }
}

/// Terminal as the app opens it; under `--fixture` the opener only says what it would have run.
func fleetTerminalOpener() -> TerminalOpener { CommandLine.arguments.contains("--fixture") ? FixtureTerminalOpener() : WorkspaceTerminalOpener() }
