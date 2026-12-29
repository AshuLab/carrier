import SwiftUI

/// The window's whole content: the first-run flow while `presenter` shows it, else the sidebar and the page.
/// They are not both in the tree: the flow takes the keyboard and VoiceOver whole, and what is behind it neither acts nor is read.
/// The swap is a fade (none with Reduce Motion).
struct WindowRootView: View {
    let model: PanelModel
    let presenter: OnboardingPresenter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if presenter.isShowing {
                OnboardingView(tools: presenter.tools, choices: presenter.choices) { presenter.finish($0) }
                    .transition(.opacity)
            } else {
                PanelView(model: model)
                    .hostPermissionAlerts(WindowController.shared.hostPermissions)
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: presenter.isShowing)
    }
}
