import CarrierCore
import CarrierUI
import SwiftUI

/// The first run: welcome, what is needed, the server, all set. No way to skip it: with no server the app has nothing to show.
/// The server step adds the server through `ServerEntry`; the last step says how it fits and ends the flow.
struct OnboardingView: View {
    enum Step: Int, CaseIterable { case welcome, needs, server, done }

    let servers: PhoneServers
    let finish: () -> Void
    @State private var step: Step
    @State private var forward = true
    @State private var model = ServerEntryModel()
    @State private var scanning = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(servers: PhoneServers, finish: @escaping () -> Void) {
        self.servers = servers
        self.finish = finish
        _step = State(initialValue: servers.script.step ?? .welcome)
    }

    var body: some View {
        ZStack {
            switch step {
            case .welcome: WelcomeStep()
            case .needs: NeedsStep()
            case .server: ServerStep(model: model, servers: servers, scan: startScan)
            case .done: DoneStep(server: model.added)
            }
        }
        .transition(reduceMotion ? .opacity : .push(from: forward ? .trailing : .leading))
        .id(step)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .safeAreaInset(edge: .bottom, spacing: 0) { bar }
        .themedWindowBackground()
        .fullScreenCover(isPresented: $scanning) {
            ScannerScreen(found: { text in
                scanning = false
                Task { await model.scanned(text) }
            }, close: { scanning = false })
        }
        .sensoryFeedback(.success, trigger: model.added?.id)
        .sensoryFeedback(.error, trigger: model.outcomes) { _, _ in model.problem != nil }
        .task { await servers.script.run(model: model) }
        .onChange(of: model.succeeded) { _, now in if now { go(.done) } }
    }

    private var bar: some View {
        let position = step.rawValue + 1
        let count = Step.allCases.count
        return switch step {
        case .welcome: OnboardingBar(position: position, count: count, title: Copy.onboardingContinue(), icon: .arrowRight) { go(.needs) }
        case .needs: OnboardingBar(position: position, count: count, back: { go(.welcome) }, title: Copy.onboardingContinue(), icon: .arrowRight) { go(.server) }
        case .server:
            OnboardingBar(position: position, count: count, back: { go(.needs) }, title: model.checking ? Copy.phoneChecking() : Copy.phoneAddServer(), busy: model.checking, enabled: model.canAdd) {
                Task { await model.add() }
            }
        case .done: OnboardingBar(position: position, count: count, title: Copy.phoneGetStarted(), icon: .arrowRight, next: finish)
        }
    }

    /// Scan code: the camera is asked for now, and a refusal leaves the typing with a line that says so.
    private func startScan() {
        Task {
            model.scanProblem = await ScanAccess.check()
            scanning = model.scanProblem == nil
        }
    }

    private func go(_ next: Step) {
        forward = next.rawValue > step.rawValue
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.35)) { step = next }
    }
}

/// Step 1: the icon, what the app is, and Continue.
private struct WelcomeStep: View {
    var body: some View {
        VStack(spacing: Tokens.Space.s24) {
            OnboardingIcon(side: 104)
            OnboardingHeading(title: Copy.phoneWelcomeTitle(), lead: Copy.phoneWelcomeLead(), large: true)
        }
        .padding(.horizontal, Tokens.Space.s28)
        .frame(maxWidth: 460)
    }
}

/// Step 2: what the server needs and the iPhone needs. Tailscale is a reminder with no state: iOS does not let an app see another app's VPN, so the real test is the next step.
private struct NeedsStep: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        ScrollView {
            VStack(spacing: Tokens.Space.s24) {
                OnboardingHeading(title: Copy.phoneNeedsTitle(), lead: Copy.phoneNeedsLead())
                VStack(spacing: Tokens.Space.s12) {
                    row(icon: .world, title: Copy.phoneNeedsTailscaleTitle(), detail: Copy.phoneNeedsTailscaleDetail()) {
                        Button { openTailscale() } label: {
                            Label { Text(Copy.phoneOpenTailscale()) } icon: { Glyph(.externalLink, size: 13) }.scaledFont(14, weight: .semibold)
                        }
                        .buttonStyle(.glass).controlSize(.regular).padding(.top, Tokens.Space.s4)
                    }
                    row(icon: .server, title: Copy.phoneNeedsServerTitle(), detail: Copy.phoneNeedsServerDetail()) {
                        CommandChip(command: "carrier server install --listen tailscale").padding(.top, Tokens.Space.s4)
                        Text(Copy.phoneNeedsServerMac()).scaledFont(13).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(.horizontal, Tokens.Space.s24).padding(.top, Tokens.Space.s32).padding(.bottom, Tokens.Space.s16)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
    }

    private func row<Extra: View>(icon: AppIcon, title: String, detail: String, @ViewBuilder extra: () -> Extra) -> some View {
        HStack(alignment: .top, spacing: Tokens.Space.s12) {
            OnboardingTile { Glyph(icon, size: 18) }
            VStack(alignment: .leading, spacing: Tokens.Space.s4) {
                Text(title).scaledFont(16, weight: .semibold)
                Text(detail).scaledFont(14).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                extra()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(Tokens.Space.s14)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.primary.opacity(0.06)))
        .accessibilityElement(children: .contain)
    }

    /// The Tailscale app when it is installed, else its page in the App Store.
    private func openTailscale() {
        guard let app = URL(string: "tailscale://"), let store = URL(string: "https://apps.apple.com/app/tailscale/id1470499037") else { return }
        UIApplication.shared.open(app) { opened in
            if opened == false { openURL(store) }
        }
    }
}

/// Step 4: how it fits together, with the server just added.
private struct DoneStep: View {
    let server: ServerRecord?

    var body: some View {
        ScrollView {
            VStack(spacing: Tokens.Space.s24) {
                OnboardingIcon(side: 72, badge: true)
                OnboardingHeading(title: Copy.phoneDoneTitle(), lead: Copy.phoneDoneLead())
                VStack(spacing: 0) {
                    node(Copy.phoneDiagramPhoneTitle(), Copy.phoneDiagramPhoneDetail()) { Glyph(.message, size: 18) }
                    link(Copy.phoneDiagramLink())
                    node(server?.name ?? "", Copy.phoneDiagramServerDetail()) { ServerGlyph(icon: server?.icon ?? .carrier, size: 18) }
                    link(nil)
                    node(Copy.onboardingDiagramAgentsTitle(), Copy.onboardingDiagramAgentsDetail()) {
                        VStack(spacing: Tokens.Space.s2) {
                            ProviderMark(name: "claude", size: 14)
                            ProviderMark(name: "codex", size: 14)
                        }
                    }
                }
            }
            .padding(.horizontal, Tokens.Space.s24).padding(.top, Tokens.Space.s32).padding(.bottom, Tokens.Space.s16)
            .frame(maxWidth: 460)
            .frame(maxWidth: .infinity)
        }
    }

    private func node<Icon: View>(_ title: String, _ detail: String, @ViewBuilder icon: () -> Icon) -> some View {
        HStack(spacing: Tokens.Space.s12) {
            OnboardingTile { icon() }
            VStack(alignment: .leading, spacing: Tokens.Space.s1) {
                Text(title).scaledFont(16, weight: .semibold)
                Text(detail).scaledFont(14).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(Tokens.Space.s12)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.primary.opacity(0.06)))
        .accessibilityElement(children: .combine)
    }

    /// The dashed line between two nodes, with what carries it beside it.
    private func link(_ label: String?) -> some View {
        HStack(spacing: Tokens.Space.s10) {
            Path { path in
                path.move(to: CGPoint(x: 1, y: 0))
                path.addLine(to: CGPoint(x: 1, y: 24))
            }
            .stroke(Color.primary.opacity(0.3), style: StrokeStyle(lineWidth: 2, dash: [3, 3])).frame(width: 2, height: 24)
            if let label { Text(label).scaledFont(12).foregroundStyle(.tertiary) }
            Spacer()
        }
        .padding(.leading, Tokens.Space.s30)
        .accessibilityHidden(true)
    }
}
