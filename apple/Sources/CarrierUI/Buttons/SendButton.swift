import CarrierCore
import SwiftUI

public struct SendButton: View {
    private let turn: SendTurn
    private let written: Bool
    private let canSend: Bool
    private let sending: Bool
    private let sends: Int
    private let sendHelp: String
    private let send: () -> Void
    private let stop: () -> Void
    @State private var sentAt: Date?
    #if os(macOS)
    @Environment(\.pieceTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(Preference.chatSendKey) private var sendKey
    @AppStorage(Preference.appearanceGlass) private var glassOn
    @Namespace private var drops
    #endif

    public init(
        turn: SendTurn = SendTurn(), written: Bool, canSend: Bool, sending: Bool = false, sends: Int = 0, sendHelp: String = "",
        send: @escaping () -> Void, stop: @escaping () -> Void = {}
    ) {
        (self.turn, self.written, self.canSend, self.sending, self.sends) = (turn, written, canSend, sending, sends)
        (self.sendHelp, self.send, self.stop) = (sendHelp, send, stop)
    }

    private var action: SendButtonAction { sendButton(turn, written: written).action }
    private var enabled: Bool { action == .stop || canSend }

    private var name: String {
        switch action {
        case .send: Copy.chatSend()
        case .steer: Copy.chatSteer()
        case .queue: Copy.chatQueue()
        case .interrupt: Copy.chatInterrupt()
        case .stop: Copy.chatStop()
        }
    }

    public var body: some View {
        face
            .disabled(enabled == false)
            .accessibilityLabel(name)
            .onChange(of: sends) { sentAt = Date() }
    }

    private func press() {
        let button = sendButton(turn, written: written, sentAt: sentAt)
        guard button.takesClick else { return }
        if button.action == .stop { return stop() }
        sentAt = Date()
        send()
    }

    #if os(macOS)
    private var word: String? { action == .steer || action == .queue || action == .interrupt ? name : nil }

    private var tint: Color { action == .interrupt ? Color.orange.mix(with: .black, by: 0.35) : theme.accentGlass }

    private var still: Bool { reduceMotion || glassOn == false }

    private var help: String {
        let key = sendKey == .return ? "↩" : "⌘↩"
        return switch action {
        case .send: sendHelp
        case .steer: Copy.chatSteerHelp(key: key)
        case .queue: Copy.chatQueueHelp(key: key)
        case .interrupt: Copy.chatInterruptHelp(key: key)
        case .stop: name
        }
    }

    private var face: some View {
        Button(action: press) {
            GlassEffectContainer(spacing: Tokens.Space.s6) {
                HStack(spacing: Tokens.Space.s6) {
                    if let word {
                        drop(Text(word).scaledFont(12, weight: .semibold).padding(.horizontal, Tokens.Space.s14).frame(height: Self.side), in: Capsule())
                            .glassEffectID("word", in: drops)
                    }
                    drop(
                        Glyph(action == .stop ? .stopFilled : .arrowUp, size: action == .stop ? 12 : 14, bold: true).glyphKick(sends).frame(width: Self.side, height: Self.side),
                        in: Circle()
                    )
                    .glassEffectID("circle", in: drops)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .animation(still ? nil : .smooth(duration: 0.25), value: enabled)
        .animation(still ? nil : .bouncy(duration: 0.45), value: word)
        .help(help)
    }

    private func drop<Content: View, S: InsettableShape>(_ content: Content, in shape: S) -> some View {
        content.foregroundStyle(enabled ? .white : .secondary)
            .glassSurface(enabled ? .regular.tint(tint).interactive() : .regular, flat: enabled ? tint : Color.primary.opacity(0.08), in: shape)
    }
    #else
    @ViewBuilder private var face: some View {
        if action == .stop {
            Button(action: press) {
                Image(systemName: "square.fill").scaledFont(11).foregroundStyle(Color.primary)
                    .frame(width: Self.side, height: Self.side)
                    .background(Circle().fill(Color.themeWindow))
                    .overlay(Circle().strokeBorder(Color.primary, lineWidth: 1.5))
                    .frame(width: 44, height: 44).contentShape(Circle())
            }
        } else if sending {
            ProgressView().frame(width: 44, height: 44).accessibilityLabel(Copy.phoneNewSessionSending())
        } else {
            Button(action: press) {
                Image(systemName: "arrow.up").scaledFont(15, weight: .bold).foregroundStyle(.white)
                    .frame(width: Self.side, height: Self.side)
                    .background(Circle().fill(canSend ? Color.accentColor : Color(.systemGray3)))
                    .frame(width: 44, height: 44).contentShape(Circle())
            }
            .accessibilityHint(action == .queue ? Copy.phoneChatQueued() : "")
        }
    }
    #endif

    private static let side = CarrierButtonStyle.Size.large.height
}
