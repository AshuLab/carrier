import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// Fleet's setup, which is the page while there is no `engine.json` (docs/adr/app/0088): four steps with Me, five with Bots, one at a time in a column in the middle, with the footer under it and "Skip the rest" at the page's
/// bottom right from the second step. It holds the flow and the draft; what each step says comes from `CarrierCore/Fleet/`. Finish asks the host to make the file (`createFleetConfig`), and the page that takes
/// its place is the home of Fleet, which `FleetState` chooses: the wizard does not close itself.
/// A move slides like the first-run flow's (`OnboardingStepMotion`).
struct FleetSetupView: View {
    /// Settings, on a page: Providers when no account is signed in, Projects when there is nothing to watch.
    let openSettings: (SettingsPage) -> Void
    private let model = FleetModel.shared

    @State private var flow: FleetSetupFlow
    @State private var draft: FleetDraft
    /// Whether the person has changed something or gone on: until then, new facts (a bot that came) start the draft again from the defaults.
    @State private var touched = false
    @State private var leaving: Leaving?
    @State private var moved = false
    @State private var finishing = false
    @State private var notice: FleetNotice?

    /// The step that is going out while the next comes in.
    private struct Leaving: Equatable {
        let step: FleetStep
        let direction: OnboardingDirection
    }

    init(openSettings: @escaping (SettingsPage) -> Void) {
        self.openSettings = openSettings
        let facts = MainActor.assumeIsolated { FleetModel.shared.facts }
        let start = FleetDraft.defaults(facts)
        _draft = State(initialValue: start)
        _flow = State(initialValue: FleetSetupFlow(mode: start.mode))
    }

    var body: some View {
        let facts = model.facts
        ZStack(alignment: .bottomTrailing) {
            ZStack {
                if let leaving { stage(leaving.step, role: .leaving, direction: leaving.direction, facts) }
                stage(flow.step, role: .arriving, direction: flow.direction, facts)
            }
            .overlay(alignment: .top) {
                if let notice { ProblemNotice(title: notice.title, detail: notice.detail, failed: notice.failed).frame(maxWidth: 520).padding(Tokens.Space.s16) }
            }
            if flow.skipAvailable { FleetSkip(enabled: draft.canFinish(facts) && finishing == false) { finish(facts) } }
        }
        .clipped()
        .task {
            await model.refresh(projects: true)
        }
        .onChange(of: facts) { _, new in follow(new) }
        // the person signs in, makes a bot or adds a project somewhere else and comes back
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in Task { await model.refresh(projects: true) } }
        .onChange(of: flow.step) { AccessibilityNotification.Announcement(flow.positionText()).post() }
    }

    private func stage(_ step: FleetStep, role: OnboardingStepMotion.Role, direction: OnboardingDirection, _ facts: FleetFacts) -> some View {
        OnboardingStage(columnWidth: 520, topInset: Tokens.Space.none) { page(step, facts) }
            .modifier(OnboardingStepMotion(role: role, direction: direction, moves: moved))
            .environment(\.onboardingRises, moved)
            .environment(\.onboardingActive, role == .arriving)
            .allowsHitTesting(role == .arriving)
            .accessibilityHidden(role == .leaving)
            .accessibilityElement(children: .contain).accessibilityLabel(flow.positionText())
            .id(step)
    }

    @ViewBuilder private func page(_ step: FleetStep, _ facts: FleetFacts) -> some View {
        let editing = Binding(get: { draft }, set: { draft = $0; touched = true; notice = nil })
        let nav = FleetNav(
            flow: flow, canContinue: step.canContinue(facts) && (flow.isLast == false || draft.canFinish(facts)), finishing: finishing, back: { move { $0.goBack() } }, next: { touched = true; move { $0.advance() } },
            finish: { finish(facts) })
        let check = { _ = Task { await model.refresh(projects: true) } }
        switch step {
        case .who:
            FleetWhoStep(facts: facts, draft: editing, nav: nav, choose: { choose($0, facts) }, looking: model.looking) { check() }
        case .ids:
            FleetIdsStep(facts: facts, draft: editing, nav: nav, looking: model.looking) { check() }
        case .providers:
            FleetProvidersStep(facts: facts, draft: editing, nav: nav, looking: model.looking, checkAgain: { check() }, openProviders: { openSettings(.providers) })
        case .repos:
            FleetReposStep(facts: facts, draft: editing, nav: nav, looking: model.looking, checkAgain: { check() }, openProjects: { openSettings(.projects) })
        case .summary:
            FleetSummaryStep(facts: facts, draft: draft, nav: nav)
        }
    }

    private func choose(_ mode: FleetMode, _ facts: FleetFacts) {
        draft.choose(mode, facts)
        flow.choose(mode)
        touched = true
    }

    /// The facts changed: the draft follows them, and a setup nobody has touched opens in the mode they call for.
    private func follow(_ facts: FleetFacts) {
        let next = draft.following(facts, touched: touched)
        if next != draft { draft = next }
        if touched == false, flow.mode != draft.mode { flow = FleetSetupFlow(mode: draft.mode) }
    }

    /// One move at a time: a second press while the first is still sliding does nothing.
    private func move(_ change: (inout FleetSetupFlow) -> Bool) {
        guard leaving == nil else { return }
        let from = flow.step
        var next = flow
        guard change(&next) else { return }
        moved = true
        notice = nil
        leaving = Leaving(step: from, direction: next.direction)
        flow = next
        Task {
            try? await Task.sleep(for: .milliseconds(280))
            leaving = nil
        }
    }

    /// Finish and Skip the rest are the same: the host makes the file from the draft as it is, with the defaults for the rest. Fleet stays stopped.
    private func finish(_ facts: FleetFacts) {
        guard finishing == false, let request = draft.request(facts) else { return }
        finishing = true
        notice = nil
        Task {
            let outcome = await createFleetConfig(request, on: HostConnections.shared.thisMac.client)
            // the page that takes the wizard's place follows what the host says of the file
            await model.refresh()
            finishing = false
            notice = fleetNotice(outcome)
        }
    }
}
