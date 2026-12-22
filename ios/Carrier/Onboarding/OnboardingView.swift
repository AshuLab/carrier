import CarrierCore
import CarrierUI
import SwiftUI

/// What the onboarding shows: a step, or a state of the connect step.
enum OnboardingScreen: Hashable {
    case splash, welcome, connect, address, token, noAnswer, done

    /// The dot that is on.
    var position: Int {
        switch self {
        case .splash, .welcome: 1
        case .connect, .address, .token, .noAnswer: 2
        case .done: 3
        }
    }
}

/// The first run: welcome, connect, connected. No way to skip it: with no server the app has nothing to show.
/// The introduction again (`replay`, from Settings > About) is the welcome step alone, closed by its button.
/// Add Remote Host is the same view with `adding`: the connect step alone, with a close button, no dots, and it closes once the host is added.
/// The connect step adds the host through `ServerEntry`, by its code or its address, and shows what the host asked for or that nothing answered.
struct OnboardingView: View {
    enum Step: CaseIterable { case welcome, connect, done }

    let servers: PhoneServers
    /// The app is starting from closed: the mark flies in before the first step.
    let splashing: Bool
    let adding: Bool
    let replay: Bool
    let finish: () -> Void
    @State private var step: Step
    /// The address is being typed instead of scanned.
    @State private var typing = false
    @State private var model = ServerEntryModel()
    @State private var scanning = false
    private let assemble: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(servers: PhoneServers, splashing: Bool = false, adding: Bool = false, replay: Bool = false, finish: @escaping () -> Void) {
        self.servers = servers
        self.adding = adding
        self.replay = replay
        self.splashing = splashing
        assemble = splashing
        self.finish = finish
        _step = State(initialValue: adding ? .connect : servers.script.step ?? .welcome)
    }

    private var screen: OnboardingScreen {
        if splashing { return .splash }
        switch step {
        case .welcome: return .welcome
        case .done: return .done
        case .connect:
            return switch model.problem {
            case .needsToken: .token
            case .noAnswer: .noAnswer
            case nil: typing ? .address : .connect
            default: .address
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            if let back { topBar(back) }
            ZStack {
                content.transition(.opacity)
            }
            .id(screen)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .travellingMark(to: screen, assemble: assemble)
        .safeAreaInset(edge: .bottom, spacing: 0) { foot }
        .smoothly(0.35, value: screen)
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
        .onChange(of: model.succeeded) { _, now in if now { if adding { finish() } else { step = .done } } }
        // a problem that has no screen of its own is a card of the address form, which stays once the address is edited
        .onChange(of: model.outcomes) { if screen == .address { typing = true } }
    }

    @ViewBuilder private var content: some View {
        switch screen {
        case .splash: SplashContent()
        case .welcome: WelcomeStep()
        case .connect: ConnectScreen(servers: servers)
        case .address: ServerStep(model: model, servers: servers)
        case .token: TokenScreen(model: model)
        case .noAnswer: NothingAnsweredScreen(address: model.address)
        case .done: ConnectedStep(server: model.added)
        }
    }

    private var back: (() -> Void)? {
        switch screen {
        case .splash, .welcome, .done: nil
        case .connect: adding ? finish : { step = .welcome }
        case .address: { typing = false; model.edited() }
        case .token, .noAnswer: { model.dismiss() }
        }
    }

    /// The step's dot, which Add Remote Host has none of.
    private var dot: Int? { adding || replay ? nil : screen.position }

    /// Back at the left (close, on the first screen of Add Remote Host), and the small mark in the middle.
    private func topBar(_ back: @escaping () -> Void) -> some View {
        let closes = adding && screen == .connect
        return ZStack(alignment: .topLeading) {
            MarkSlot(screen: screen, width: 65).padding(.top, 28).frame(maxWidth: .infinity)
            Button(action: back) { Glyph(closes ? .close : .chevronLeft, size: 18, bold: true).frame(width: 30, height: 30) }
                .buttonStyle(.glass).buttonBorderShape(.circle)
                .accessibilityLabel(closes ? Copy.phoneServersClose() : Copy.onboardingBack())
                .padding(.leading, Tokens.Space.s16)
        }
        .frame(height: 66, alignment: .top)
    }

    @ViewBuilder private var foot: some View {
        switch screen {
        case .splash: EmptyView()
        case .welcome:
            OnboardingFoot(position: dot, title: replay ? Copy.phoneServersClose() : Copy.phoneGetStarted(), action: replay ? finish : { step = .connect }) { EmptyView() }
        case .connect:
            OnboardingFoot(position: dot, title: model.checking ? Copy.phoneChecking() : Copy.phoneScanCode(), symbol: "qrcode.viewfinder", busy: model.checking, action: startScan) {
                OnboardingLink(title: Copy.phoneTypeAddress()) { typing = true }
            }
        case .address:
            OnboardingFoot(position: dot, title: model.checking ? Copy.phoneChecking() : Copy.phoneAddServer(), busy: model.checking, enabled: model.canAdd, action: add) {
                OnboardingLink(title: Copy.phoneScanInstead(), action: startScan)
            }
        case .token:
            OnboardingFoot(position: dot, title: model.checking ? Copy.phoneChecking() : Copy.phoneTokenConnect(), busy: model.checking, enabled: model.canAdd, action: add) { EmptyView() }
        case .noAnswer:
            OnboardingFoot(position: dot, title: model.checking ? Copy.phoneChecking() : Copy.phoneTryAgain(), symbol: "arrow.clockwise", busy: model.checking, action: add) {
                OnboardingLink(title: Copy.phoneChangeAddress()) {
                    typing = true
                    model.dismiss()
                }
            }
        case .done:
            OnboardingFoot(position: dot, title: Copy.phoneOpenSessions(), action: finish) { EmptyView() }
        }
    }

    private func add() {
        Task { await model.add() }
    }

    /// Scan code: the camera is asked for now, and a refusal leaves the typing with a line that says so.
    private func startScan() {
        // the Simulator has no camera: fixture mode can still show the screen
        if servers.fixtureMode, CommandLine.arguments.contains("--fixture-scan") {
            scanning = true
            return
        }
        Task {
            model.scanProblem = await ScanAccess.check()
            scanning = model.scanProblem == nil
            if model.scanProblem != nil { typing = true }
        }
    }
}

/// Step 1: the mark cruising, what the app is, and three things it does.
private struct WelcomeStep: View {
    @Environment(\.dynamicTypeSize) private var dynamicType

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    // two spacers over and one under: the mark sits a little above the middle
                    Spacer(minLength: Tokens.Space.s16)
                    Spacer(minLength: 0)
                    MarkSlot(screen: .welcome, width: 250)
                        .frame(maxWidth: .infinity)
                        .background(alignment: .top) { Wakes(trails: true).offset(y: -95) }
                    VStack(spacing: 0) {
                        OnboardingHeading(title: Copy.phoneWelcomeTitle(), lead: Copy.phoneWelcomeLead()).rise(1)
                        uses.padding(.top, Tokens.Space.s24).rise(2)
                    }
                    .onboardingColumn()
                    .padding(.top, 56)
                    Spacer(minLength: Tokens.Space.s16)
                }
                .frame(minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private var uses: some View {
        let layout = dynamicType.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: Tokens.Space.s8)) : AnyLayout(HStackLayout(spacing: Tokens.Space.s8))
        return layout {
            use(.message, Copy.phoneWelcomeFollow())
            use(.check, Copy.phoneWelcomeApprove())
            use(.pencil, Copy.phoneWelcomeNew())
        }
    }

    private func use(_ icon: AppIcon, _ title: String) -> some View {
        VStack(spacing: Tokens.Space.s8) {
            Glyph(icon, size: 22).foregroundStyle(.tint)
            Text(title).scaledFont(13).multilineTextAlignment(.center)
        }
        .padding(.vertical, Tokens.Space.s16).padding(.horizontal, Tokens.Space.s4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onboardingCard()
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}
