import CarrierCore
import CarrierUI
import SwiftUI

/// A call with a host, from when it opens until it closes.
struct CallScreen: View {
    let name: String
    private let address: ServiceAddress
    @State private var sound: CallSound
    @State private var call: PhoneCall
    @Environment(\.dismiss) private var dismiss

    init(_ record: ServerRecord) {
        name = record.name
        address = ServerRegistry.shared.address(of: record, for: .call)
        let sound = CallSound()
        _sound = State(initialValue: sound)
        _call = State(initialValue: PhoneCall(address, audio: sound))
    }

    var body: some View {
        CallFace(
            name: name, state: call.state, problem: call.problem, level: { [sound] in sound.level },
            mute: { call.mute($0) }, write: { call.write($0) }, answer: { call.answer(allow: $0) }, again: again, close: { dismiss() }
        )
        .preferredColorScheme(.dark)
        // the screen stays on, as in a call
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true; call.start() }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false; call.hangUp() }
    }

    private func again() {
        sound = CallSound()
        call = PhoneCall(address, audio: sound)
        call.start()
    }
}

/// How a call looks: the eclipse alone in the middle. A tap on it moves it up and shows what is said; a card comes only when the call waits for the person, and a message box when they rather write.
struct CallFace: View {
    let name: String
    let state: PhoneCall.State
    let problem: String?
    let level: @MainActor () -> (heard: Float, said: Float)
    let mute: (Bool) -> Void
    let write: (String) -> Void
    let answer: (Bool) -> Void
    let again: () -> Void
    let close: () -> Void

    @State var showsWords = false
    @State var isWriting = false
    @State private var draft = ""
    @State private var selection: TextSelection?
    @State private var place = CGRect.zero
    /// The last sentence, which stays to be read once it has sounded.
    @State private var said: String?

    private var words: String? { problem ?? (showsWords || asks != nil ? said : nil) }
    private var asks: String? { problem == nil ? state.asks : nil }

    private var mode: Eclipse.Mode {
        if problem != nil { return .off }
        // what it says while it waits for a permission is heard, and the light says that it waits
        if asks != nil { return .asking }
        return switch state.phase {
        case "listening", "hearing": .hearing
        case "thinking": .thinking
        case "speaking": .speaking
        case "muted": .off
        default: .joining
        }
    }

    var body: some View {
        GeometryReader { room in
            let shape = CallShape(room, words: words != nil || asks != nil, isWriting: isWriting)
            ZStack {
                Eclipse(mode: mode, place: place, level: { [mode, level] in mode == .speaking ? level().said : level().heard }).ignoresSafeArea()
                // one layout that changes, and not two: the box keeps the keyboard and the eclipse travels
                let halves = shape.isBeside ? AnyLayout(HStackLayout(spacing: shape.gap)) : AnyLayout(VStackLayout(spacing: shape.gap))
                halves {
                    figure(shape)
                    controls(shape)
                }
                // one over the other goes in the middle of the screen: a folded iPhone Duo keeps a side for its clock, which only the top of it needs
                .offset(x: shape.isBeside ? 0 : (room.safeAreaInsets.trailing - room.safeAreaInsets.leading) / 2)
            }
            .frame(width: room.size.width, height: room.size.height)
            .smoothly(0.35, value: shape)
        }
        .foregroundStyle(.white)
        .background(.black, ignoresSafeAreaEdges: .all)
        .environment(\.colorScheme, .dark)
        .smoothly(0.35, value: [words != nil, asks != nil, isWriting])
        .onChange(of: state.messageBox) { if state.messageBox == true { isWriting = true } }
        .onChange(of: state.caption, initial: true) { if let caption = state.caption { said = caption } }
    }

    private func figure(_ shape: CallShape) -> some View {
        VStack(spacing: Tokens.Space.s16) {
            header
            Spacer(minLength: 0)
            eclipse(shape)
            if shape.isSplit == false { sentence(shape) }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Tokens.Space.s16).padding(.top, shape.margin)
        .frame(maxWidth: .infinity, maxHeight: shape.figureHeight ?? .infinity)
    }

    private func controls(_ shape: CallShape) -> some View {
        VStack(spacing: shape.isLow ? Tokens.Space.s8 : Tokens.Space.s16) {
            if shape.isSplit {
                Spacer(minLength: 0)
                sentence(shape)
                Spacer(minLength: 0)
            }
            if let asks { card(asks) }
            if isWriting, problem == nil { box }
            buttons(shape)
        }
        .padding(.horizontal, Tokens.Space.s16).padding(.bottom, shape.margin)
        .frame(maxWidth: 560).frame(maxWidth: .infinity, maxHeight: shape.isSplit ? .infinity : nil)
    }

    @ViewBuilder private func sentence(_ shape: CallShape) -> some View {
        if let words {
            Text(words)
                .scaledFont(shape.isLarge ? 32 : 24, weight: .semibold).minimumScaleFactor(0.5).multilineTextAlignment(.center)
                .frame(maxWidth: 560, minHeight: shape.isSplit ? nil : 90, alignment: .top)
                .transition(.opacity)
        }
    }

    private var header: some View {
        VStack(spacing: 2) {
            Text(name).scaledFont(17, weight: .semibold)
            HStack(spacing: Tokens.Space.s6) {
                if problem == nil { Text(state.words.isEmpty ? Copy.callsPreparing() : state.words) }
                if let answered = state.answeredAt, problem == nil { Text(Date(timeIntervalSince1970: answered / 1000), style: .timer).monospacedDigit() }
            }
            .scaledFont(14).foregroundStyle(.white.opacity(0.7))
        }
    }

    /// Where the eclipse stands, and what is tapped: the light itself is behind everything.
    private func eclipse(_ shape: CallShape) -> some View {
        Button { showsWords.toggle() } label: { Color.clear.contentShape(Circle()) }
            .buttonStyle(.plain)
            .aspectRatio(1, contentMode: .fit)
            .frame(maxWidth: shape.isSplit ? shape.side : shape.side * (words == nil ? 1 : asks == nil ? 0.7 : 0.5))
            .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { place = shape.isLow && isWriting == false ? $0.insetBy(dx: 0, dy: -$0.height * 0.2) : $0 }
            .accessibilityLabel(showsWords ? Copy.phoneCallHideWords() : Copy.phoneCallShowWords())
            .accessibilityValue(state.caption ?? "")
            .disabled(problem != nil)
    }

    private var box: some View {
        PhoneMessageBox(
            text: $draft, selection: $selection, placeholder: Copy.phoneMessagePlaceholder(), canSend: state.answeredAt != nil && draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false,
            autofocus: state.messageBox != true, tray: EmptyView?.none,
            send: {
                write(draft.trimmingCharacters(in: .whitespacesAndNewlines))
                draft = ""
            }, stop: {}, plus: { EmptyView() }, agent: { _ in EmptyView() }
        )
        // the box brings its own sides
        .padding(.horizontal, -Tokens.Space.s12)
        .moving(.move(edge: .bottom).combined(with: .opacity))
    }

    private func buttons(_ shape: CallShape) -> some View {
        HStack(spacing: Tokens.Space.s16 * 2) {
            if problem == nil {
                toggle("mic.fill", on: "mic.slash.fill", state.muted ? Copy.callsUnmute() : Copy.callsMute(), state.muted) { mute(state.muted == false) }.disabled(state.answeredAt == nil)
                toggle("keyboard", on: "keyboard.chevron.compact.down", Copy.callsMessageBox(), isWriting) { isWriting.toggle() }
                round("phone.down.fill", Copy.callsHangUp(), .red) { close() }
            } else {
                round("phone.fill", Copy.callsCall(), .green) { again() }
                round("xmark", Copy.phoneServersClose(), .white.opacity(0.14)) { close() }
            }
        }
        .environment(\.callButtonSide, shape.isLow ? 52 : 68)
    }

    private func toggle(_ symbol: String, on: String, _ label: String, _ isOn: Bool, _ act: @escaping () -> Void) -> some View {
        round(isOn ? on : symbol, label, isOn ? .white : .white.opacity(0.14), ink: isOn ? .black : .white, act).accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func card(_ asks: String) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s12) {
            Text(Copy.callsAsks()).scaledFont(15, weight: .semibold)
            Text(asks).scaledFont(13, design: .monospaced).lineLimit(4).foregroundStyle(.white.opacity(0.75)).frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: Tokens.Space.s8) {
                choice(Copy.callsReject(), .white.opacity(0.14), allow: false)
                choice(Copy.callsAllow(), .accentColor, allow: true)
            }
        }
        .padding(Tokens.Space.s16)
        .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .moving(.move(edge: .bottom).combined(with: .opacity))
    }

    private func choice(_ words: String, _ color: Color, allow: Bool) -> some View {
        Button { answer(allow) } label: { Text(words).scaledFont(16, weight: .semibold).frame(maxWidth: .infinity, minHeight: 48).background(color, in: Capsule()).contentShape(Capsule()) }
            .buttonStyle(.plain)
    }

    private func round(_ symbol: String, _ label: String, _ color: Color, ink: Color = .white, _ act: @escaping () -> Void) -> some View {
        RoundCallButton(symbol: symbol, color: color, ink: ink, act: act).accessibilityLabel(label)
    }
}

private struct RoundCallButton: View {
    let symbol: String
    let color: Color
    let ink: Color
    let act: () -> Void
    @Environment(\.callButtonSide) private var side

    var body: some View {
        Button(action: act) {
            Image(systemName: symbol).font(.system(size: side * 0.37)).foregroundStyle(ink).frame(width: side, height: side).background(color, in: Circle()).contentShape(Circle())
        }
        .buttonStyle(.plain)
    }
}

private extension EnvironmentValues {
    @Entry var callButtonSide: CGFloat = 68
}

/// How a call takes the room it has: the eclipse over its controls, or each in a half, which a wide room and a phone half folded ask for.
private struct CallShape: Equatable {
    /// The controls and the words have a half of their own.
    var isSplit = false
    /// The halves are side by side, and not one over the other.
    var isBeside = false
    /// A phone on its side, or the keyboard up on a short screen.
    let isLow: Bool
    let isLarge: Bool
    /// The side of the eclipse with nothing else to show.
    let side: CGFloat
    var gap: CGFloat = Tokens.Space.s16
    /// How tall the eclipse's half is over a fold that goes across.
    var figureHeight: CGFloat?
    var margin: CGFloat { isLow ? Tokens.Space.s4 : Tokens.Space.s12 }

    init(_ room: GeometryProxy, words: Bool, isWriting: Bool) {
        let size = room.size
        isLow = size.height < 430
        isLarge = min(size.width, size.height) >= 600
        side = max(400, min(size.width, size.height) * 0.6)
        if #available(iOS 27.1, *), let fold = room.reservedRegions(kind: .division).first(where: \.isActive)?.frame {
            // half folded: nothing stands on the fold
            isSplit = true
            isBeside = fold.height > fold.width
            gap = isBeside ? fold.width : fold.height
            figureHeight = isBeside ? nil : fold.minY
        } else if size.width > size.height * 1.2, words || (isWriting && isLow) {
            (isSplit, isBeside) = (true, true)
        }
    }
}

/// Fixture mode's call, with no sound and no host: it walks by itself through what a call does, or stays on `--fixture-call <joining|hearing|thinking|speaking|asking|muted|stopped>`; `--fixture-call-words` starts with the words in view and `--fixture-call-write` with the message box. Not a product screen.
struct CallShowcase: View {
    private static let steps = ["joining", "hearing", "thinking", "speaking", "asking", "muted", "stopped"]
    private let held = CommandLine.arguments.firstIndex(of: "--fixture-call").flatMap { CommandLine.arguments.dropFirst($0 + 1).first }
    private let began = Date()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        TimelineView(.periodic(from: began, by: 4)) { now in
            let step = held ?? Self.steps[Int(now.date.timeIntervalSince(began) / 4) % Self.steps.count]
            CallFace(
                name: "Mac Studio", state: state(step), problem: step == "stopped" ? Copy.callsStopped(reason: Copy.callsDeviceChanged()) : nil,
                level: {
                    let t = CACurrentMediaTime(), voice = Float(0.25 + 0.75 * abs(sin(t * 2.7) * cos(t * 4.3 + 0.6)))
                    return (voice, voice)
                },
                mute: { _ in }, write: { _ in }, answer: { _ in }, again: {}, close: { dismiss() },
                showsWords: CommandLine.arguments.contains("--fixture-call-words"), isWriting: CommandLine.arguments.contains("--fixture-call-write"))
        }
    }

    private func state(_ step: String) -> PhoneCall.State {
        var state = PhoneCall.State()
        (state.phase, state.muted) = (step, step == "muted")
        if step != "joining" { state.answeredAt = began.timeIntervalSince1970 * 1000 }
        state.words = switch step {
        case "joining": Copy.callsCalling()
        case "hearing": Copy.callsListening()
        case "thinking": Copy.callsThinking()
        case "muted": Copy.callsMuted()
        default: Copy.callsSpeaking()
        }
        if step == "speaking" { state.caption = "Two are still working. The one about the pages waits for you." }
        if step == "asking" { (state.caption, state.asks) = ("I need your permission to merge it.", "Bash: gh pr merge 2258") }
        return state
    }
}
