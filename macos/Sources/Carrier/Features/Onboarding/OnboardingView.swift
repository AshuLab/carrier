import CarrierCore
import CarrierUI
import SwiftUI

/// The first-run flow, which takes the whole window while it is on: five steps (welcome, look, agents and programs, permissions, all set) one at a time, in a column of fixed width in
/// the middle, under the transparent title bar. `exit(.finished)` is Start using Carrier and `exit(.skipped)` is Skip for now; what ends it, and what comes after, is the caller's.
/// A move slides the new step in from the side it came from while the old one fades out (`OnboardingStepMotion`); Reduce Motion crossfades them.
struct OnboardingView: View {
    let tools: OnboardingTools
    let exit: (OnboardingExit) -> Void

    init(tools: OnboardingTools, exit: @escaping (OnboardingExit) -> Void) {
        self.tools = tools
        self.exit = exit
    }

    /// The step that is going out while the next comes in.
    private struct Leaving: Equatable {
        let step: OnboardingStep
        let direction: OnboardingDirection
    }

    @State private var progress = OnboardingProgress()
    @State private var leaving: Leaving?
    /// The first step is there when the window opens; the ones after it come in by a move.
    @State private var moved = false

    var body: some View {
        ZStack {
            if let leaving {
                stage(leaving.step, role: .leaving, direction: leaving.direction)
            }
            stage(progress.step, role: .arriving, direction: progress.direction)
        }
        .ignoresSafeArea(.container, edges: .top)
        .clipped()
        .background(Color.themeWindow.ignoresSafeArea())
        .themed()
        .onChange(of: progress.step) { AccessibilityNotification.Announcement(progress.step.positionText()).post() }
    }

    private func stage(_ step: OnboardingStep, role: OnboardingStepMotion.Role, direction: OnboardingDirection) -> some View {
        OnboardingStage { page(step) }
            .modifier(OnboardingStepMotion(role: role, direction: direction, moves: moved))
            .environment(\.onboardingRises, moved)
            .environment(\.onboardingActive, role == .arriving)
            .allowsHitTesting(role == .arriving)
            .accessibilityHidden(role == .leaving)
            .accessibilityElement(children: .contain).accessibilityLabel(step.positionText())
            .id(step)
    }

    @ViewBuilder private func page(_ step: OnboardingStep) -> some View {
        switch step {
        case .welcome: OnboardingWelcomeStep(next: advance) { exit(.skipped) }
        case .look: OnboardingLookStep(back: goBack, next: advance)
        case .tools: OnboardingToolsStep(tools: tools, back: goBack, next: advance)
        case .permissions: OnboardingPermissionsStep(back: goBack, next: advance)
        case .done: OnboardingDoneStep(tools: tools) { exit(.finished) }
        }
    }

    private func advance() { move { $0.advance() } }

    private func goBack() { move { $0.goBack() } }

    /// One move at a time: a second press while the first is still sliding waits for nothing and does nothing.
    private func move(_ change: (inout OnboardingProgress) -> Bool) {
        guard leaving == nil else { return }
        let from = progress.step
        var next = progress
        guard change(&next) else { return }
        moved = true
        leaving = Leaving(step: from, direction: next.direction)
        progress = next
        Task {
            try? await Task.sleep(for: .milliseconds(280))
            leaving = nil
        }
    }
}

/// A step's room: the column, vertically centered in the window under the title bar, and scrolling only when the window is too short for it.
/// Fleet's setup is the same stage inside the page, in a narrower column and under the header the page already has (`topInset` 0).
struct OnboardingStage<Content: View>: View {
    var columnWidth: CGFloat = 600
    var topInset = HeaderMetrics.height
    @ViewBuilder let content: Content

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                content.frame(width: columnWidth)
                    .padding(.top, topInset).padding(.bottom, Tokens.Space.s24)
                    .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}
