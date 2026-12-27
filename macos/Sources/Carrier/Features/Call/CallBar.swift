import CarrierCore
import CarrierUI
import SwiftUI

/// The call at the sidebar's foot, between Settings and Usage: a Call button that becomes the call itself, as wide as the room between the two. What the call is made of is chosen in Settings, Calls.
struct CallBar: View {
    private let call = CallController.shared

    /// The first call after choosing a voice waits for its download: said with how much is left.
    private var waiting: String? {
        guard call.active, call.phase == .preparing, let part = CallModels.shared.downloading(call.language, of: call.setup.model) else { return nil }
        return Copy.callsVoiceDownloading(percent: "\(Int(part * 100))")
    }

    var body: some View {
        VStack(spacing: Tokens.Space.none) {
            if let request = call.request {
                CallRequestView(card: request, answering: call.conversation?.isAnswering(request.approvalId) == true, open: { call.showConversation() }) { call.answer(request, allow: $0) }
                    .padding(.horizontal, Tokens.Space.s10).padding(.top, Tokens.Space.s8).padding(.bottom, Tokens.Space.s6).transition(.opacity)
            }
            face(bare: call.request != nil)
        }
        .background { if call.request != nil { RoundedRectangle(cornerRadius: CallFace.height / 2, style: .continuous).fill(Color.primary.opacity(0.09)) } }
        .animation(.smooth(duration: 0.25), value: call.request)
        .nativeContextMenu { callMenu(call) }
    }

    /// The call's own face, which the floating control shows too.
    func face(bare: Bool) -> CallFace {
        CallFace(
            active: call.active, phase: call.phase, answeredAt: call.answeredAt, muted: call.muted, waiting: waiting, sound: { call.sound(at: $0) },
            start: { call.toggle() }, mute: { call.toggleMute() }, hangUp: { call.hangUp() },
            open: { call.showConversation() },
            // the models take a while to load the first time
            warm: { Task { await CallModels.shared.warm(call.language) } }, bare: bare)
    }
}

/// One capsule in its two shapes. At rest, a handset and a word. In a call, the microphone at one end, the same handset at the other, turned down and red, and between them the time with the voice opening to both sides of it.
struct CallFace: View {
    let active: Bool
    let phase: CallPhase
    let answeredAt: Date?
    let muted: Bool
    /// What it is waiting for, in place of the phase.
    var waiting: String?
    let sound: (Date) -> VoiceSound
    var start: () -> Void = {}
    var mute: () -> Void = {}
    var hangUp: () -> Void = {}
    /// Opens the conversation: what a press on the time does.
    var open: () -> Void = {}
    var warm: () -> Void = {}
    /// On a surface that holds more than the call, which draws the fill.
    var bare = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @State private var hovered = false

    static let height: CGFloat = 32
    private var stopped: Bool { if case .stopped = phase { active } else { false } }

    /// The room between Settings and Usage, and how wide the word is.
    @State private var full: CGFloat = 0
    @State private var word: CGFloat = 0
    private static let button: CGFloat = 26
    private var resting: CGFloat { Tokens.Space.s3 + Self.button + word + Tokens.Space.s12 }

    /// Each piece has its place and its size from the start: only the capsule grows, the handset travels and the rest fades, so nothing is squeezed or cut on the way.
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: Self.height / 2, style: .continuous).fill(Color.primary.opacity(bare ? 0 : hovered && active == false ? 0.15 : 0.09))
                .frame(width: active ? full : resting)
            if active {
                HStack(spacing: Tokens.Space.none) {
                    if stopped == false {
                        CallControl(name: muted ? Copy.callsUnmute() : Copy.callsMute(), action: .mute, fill: muted ? .primary : Color.primary.opacity(0.1), press: mute) {
                            Glyph(muted ? .microphoneOff : .microphone, size: 14).foregroundStyle(muted ? Color(nsColor: .windowBackgroundColor) : .primary)
                        }
                    }
                    middle.frame(maxWidth: .infinity)
                    Color.clear.frame(width: Self.button, height: Self.button)
                }
                .padding(Tokens.Space.s3).frame(width: full)
                // it comes once there is room for it, and leaves before the room does
                .transition(.asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.2).delay(reduceMotion ? 0 : 0.18)), removal: .opacity.animation(.easeOut(duration: 0.08))))
            }
            Text(Copy.callsCall()).scaledFont(12, weight: .medium).fixedSize()
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { word = $0 }
                .offset(x: (Tokens.Space.s3 + Self.button - Tokens.Space.s12) / 2).opacity(active ? 0 : 1)
                // gone before the handset crosses it, back once the handset is in its place
                .animation(.easeOut(duration: active ? 0.03 : 0.18).delay(active || reduceMotion ? 0 : 0.3), value: active)
                .accessibilityHidden(true)
            CallControl(name: stopped ? Copy.chatClose() : Copy.callsHangUp(), action: .hangUp, fill: active ? stopped ? Color.primary.opacity(0.1) : .red : .clear, press: hangUp) {
                ZStack {
                    if stopped { Glyph(.close, size: 14) } else {
                        Glyph(.callFilled, size: 14).foregroundStyle(active ? .white : .primary).rotationEffect(.degrees(active ? 135 : 0))
                    }
                }
            }
            .offset(x: active ? full / 2 - Tokens.Space.s3 - Self.button / 2 : Tokens.Space.s3 + Self.button / 2 - resting / 2)
            .accessibilityHidden(active == false)
            // the whole capsule is the button until there is a call
            if active == false {
                Button(action: start) { Color.clear.contentShape(Capsule()) }
                    .buttonStyle(.plain).frame(width: resting).help(named(Copy.callsStart(), .call)).accessibilityLabel(Copy.callsStart())
                    .onHover { hovered = $0; if $0 { warm() } }
            }
        }
        // a width of its own to go down to: the pieces are as wide as the room was, and would hold it there
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: Self.height).fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { full = $0 }
        .animation(reduceMotion ? .easeOut(duration: 0.15) : .spring(duration: 0.42, bounce: 0.12), value: active)
        .animation(.smooth(duration: 0.25), value: muted)
        .animation(.smooth(duration: 0.25), value: stopped)
        .animation(.smooth(duration: 0.25), value: answeredAt)
        .onChange(of: stopped) { if stopped { AccessibilityNotification.Announcement(phase.title()).post() } }
    }

    @ViewBuilder private var middle: some View {
        if stopped {
            Text(phase.title()).scaledFont(11).foregroundStyle(.secondary).lineLimit(4).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, Tokens.Space.s10).padding(.trailing, Tokens.Space.s8).help(phase.title())
        } else {
            Button(action: open) {
                // what the drawing says by moving is said in a word
                if reduceMotion {
                    HStack(spacing: Tokens.Space.s8) {
                        time
                        if answeredAt != nil { Text(phase.title()).scaledFont(12).foregroundStyle(.secondary).lineLimit(1) }
                    }
                } else {
                    VoiceWave(waits: phase == .thinking || phase == .preparing || phase == .calling, dimmed: phase == .muted, sound: sound) { time }.frame(height: 24).contentShape(Rectangle())
                }
            }
            .buttonStyle(.plain).disabled(answeredAt == nil)
            .padding(.horizontal, Tokens.Space.s8)
            .help(answeredAt == nil ? phase.title() : "\(phase.title()) · \(Copy.callsSeeConversation())").accessibilityLabel(phase.title())
            .accessibilityValue(answeredAt.map { Text($0, style: .timer) } ?? Text(waiting ?? "")).accessibilityHint(Copy.callsSeeConversation())
        }
    }

    /// On a darker pill of its own, so it reads whatever the bars do beside it.
    private var time: some View {
        ZStack {
            if let answeredAt { Text(answeredAt, style: .timer).monospacedDigit() } else { Text(waiting ?? phase.title()).monospacedDigit() }
        }
        .scaledFont(12, weight: .semibold).foregroundStyle(muted ? .secondary : .primary).lineLimit(1).fixedSize().contentTransition(.opacity)
        .padding(.horizontal, Tokens.Space.s8).padding(.vertical, Tokens.Space.s3)
        .background(Capsule().fill(Color.black.opacity(scheme == .dark ? 0.45 : 0.1)))
    }
}

/// A round button of a telephone: its fill says what it does before its icon is read.
private struct CallControl<Mark: View>: View {
    let name: String
    let action: CallAction
    let fill: Color
    let press: () -> Void
    @ViewBuilder let label: Mark
    @State private var hovered = false

    var body: some View {
        Button(action: press) {
            label.frame(width: 26, height: 26)
                .background(Circle().fill(fill)).overlay(Circle().fill(Color.primary.opacity(hovered ? 0.1 : 0)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain).onHover { hovered = $0 }.help(named(name, action)).accessibilityLabel(name)
    }
}

/// A button's name with the keys that do the same, for its tooltip.
@MainActor private func named(_ name: String, _ action: CallAction) -> String {
    [name, AppPreferences().callShortcut(action)?.text].compactMap(\.self).joined(separator: "  ")
}
