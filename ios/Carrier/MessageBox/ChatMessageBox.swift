import CarrierCore
import CarrierUI
import SwiftUI

/// The chat's message box: one row while the text fits a line (`+`, field, agent button, send), two once it wraps (the field on top at full width; under it `+` at the left, the agent as a capsule with its model in full, and send).
/// The rule of when it grows is `messageBoxExpanded`. The field is one view in both layouts, so the keyboard stays up when the box changes shape.
/// `plus` is the slot of the attach button; `tray` is the row of pictures attached, which sits above the field inside the box and keeps it on two rows; `agent` draws the agent button, round or as a capsule as it is told.
/// It is the layer of controls, so it is glass; it sits at the foot of its screen, over the keyboard when it is up. A new session's chat writes its first message in this same box (`tall`), so nothing moves when it is sent.
struct ChatMessageBox<Plus: View, Agent: View>: View {
    @Binding var text: String
    let placeholder: String
    let canSend: Bool
    /// A turn is open: with nothing written the button stops it, and with a message written it sends (the model holds it until the turn ends).
    var running = false
    /// The message is on its way to make the session: the button turns, and a second tap does nothing.
    var sending = false
    var autofocus = false
    /// Two rows from the start: a new session's first message.
    var tall = false
    var tray: AttachmentTray?
    let send: () -> Void
    let stop: () -> Void
    @ViewBuilder let plus: Plus
    /// Draws the agent button; its argument is whether the box is on two rows.
    @ViewBuilder let agent: (Bool) -> Agent

    @FocusState private var focused: Bool
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var expanded = false
    @State private var fieldHeight: CGFloat = 0
    @State private var lineHeight: CGFloat = 0
    /// How wide the words are on one line, and how wide the one-row field is (read while the box is on one row): the box goes to two rows when the words stop fitting, before the narrow field shows them on two lines for a frame.
    @State private var wordsWidth: CGFloat = 0
    @State private var oneRowWidth: CGFloat = 0

    private var wraps: Bool { (lineHeight > 0 && fieldHeight > lineHeight * 1.5) || (oneRowWidth > 0 && wordsWidth > oneRowWidth - Tokens.Space.s20 - Tokens.Space.s4) }
    private var twoRows: Bool { tall || expanded || typeSize.isAccessibilitySize || tray != nil }

    var body: some View {
        VStack(spacing: 0) {
            if let tray { tray.padding(.top, Tokens.Space.s6) }
            BoxRows(twoRows: twoRows) {
                ZStack { plus }
                TextField(placeholder, text: $text, axis: .vertical)
                    .lineLimit(1...8)
                    .scaledFont(17)
                    .focused($focused)
                    .background(alignment: .topLeading) {
                        // one line of the same font: what a wrapped field is measured against
                        Text("M").scaledFont(17).opacity(0).onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { lineHeight = $0 }
                    }
                    .background(alignment: .topLeading) {
                        // the words on one line, whatever the field's width (only the start of a long text: it is wider than the field either way)
                        Text(String(text.prefix(300))).scaledFont(17).fixedSize().opacity(0).accessibilityHidden(true)
                            .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { wordsWidth = $0 }
                    }
                    .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { fieldHeight = $0 }
                    .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { if twoRows == false { oneRowWidth = $0 } }
                    // the words are 16 pt from the box's edge at the left, the right and the top (the box adds 6 at the sides and 2 above), and 15 above the buttons
                    .padding(.horizontal, Tokens.Space.s10).padding(.top, twoRows ? Tokens.Space.s14 : Tokens.Space.s6).padding(.bottom, twoRows ? Tokens.Space.s10 : Tokens.Space.s6)
                    .accessibilityLabel(placeholder)
                agent(twoRows)
                BoxSendButton(canSend: canSend, running: running, sending: sending, send: send, stop: stop)
            }
        }
        // the round buttons are the same 11 pt from the edge at the sides and at the bottom (their circle is 34 in 44)
        .padding(.horizontal, Tokens.Space.s6).padding(.top, Tokens.Space.s2).padding(.bottom, twoRows ? Tokens.Space.s6 : Tokens.Space.s2)
        .glassSurface(.regular, flat: Color.themeCard, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .padding(.horizontal, Tokens.Space.s12).padding(.bottom, Tokens.Space.s6)
        .smoothly(value: twoRows)
        .smoothly(value: tray?.files.map(\.id))
        .onAppear { if autofocus { focused = true }; refresh() }
        .onChange(of: text) { refresh() }
        .onChange(of: wraps) { refresh() }
    }

    private func refresh() {
        expanded = messageBoxExpanded(was: expanded, text: text, wraps: wraps, largeText: false)
    }
}

/// The agent button of the chat's box: just the provider's mark in a round button, or on two rows a capsule with the model and reasoning in full.
/// VoiceOver always gets the whole agent (`label`).
struct AgentButton: View {
    /// What `ProviderMark` looks up; nil while the agent is not known.
    let icon: String?
    let words: [String]
    let label: String
    let twoRows: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            if twoRows {
                HStack(spacing: Tokens.Space.s5) {
                    mark(size: 14)
                    Text(words.isEmpty ? "…" : words.joined(separator: " · ")).lineLimit(1).truncationMode(.tail)
                    Glyph(.chevronDown, size: 9).foregroundStyle(.tertiary)
                }
                .scaledFont(13, weight: .semibold)
                .padding(.horizontal, Tokens.Space.s10).frame(height: 34)
                .background(Capsule().fill(Color.primary.opacity(0.08)))
                // 44 pt to the finger
                .padding(.vertical, 5).contentShape(Capsule())
            } else {
                mark(size: 17)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(Color.primary.opacity(0.08)))
                    .frame(width: 44, height: 44).contentShape(Circle())
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    @ViewBuilder private func mark(size: CGFloat) -> some View {
        if let icon { ProviderMark(name: icon, size: size) } else { Text("…") }
    }
}

/// The round button at the right of the box: send (grey while nothing can be sent), a spinner while the message is on its way, or stop while a turn is open (`running`) and nothing is written, drawn as an outline so it does not read as send.
private struct BoxSendButton: View {
    let canSend: Bool
    let running: Bool
    let sending: Bool
    let send: () -> Void
    let stop: () -> Void

    var body: some View {
        if running, canSend == false {
            Button(action: stop) {
                Image(systemName: "square.fill").font(.system(size: 11)).foregroundStyle(Color.primary)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(Color.themeWindow))
                    .overlay(Circle().strokeBorder(Color.primary, lineWidth: 1.5))
                    .frame(width: 44, height: 44).contentShape(Circle())
            }
            .accessibilityLabel(Copy.phoneMessageStop())
        } else if sending {
            ProgressView().frame(width: 34, height: 34).frame(width: 44, height: 44).accessibilityLabel(Copy.phoneNewSessionSending())
        } else {
            Button(action: send) {
                Image(systemName: "arrow.up").font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(canSend ? Color.accentColor : Color(.systemGray3)))
                    // the button is 44 pt to the finger, though it is drawn 34
                    .frame(width: 44, height: 44).contentShape(Circle())
            }
            .disabled(canSend == false)
            .accessibilityLabel(Copy.newSessionSend())
            // while a turn is open the message is held, and says so
            .accessibilityHint(running ? Copy.phoneChatQueued() : "")
        }
    }
}

/// The four parts of the box (plus, field, agent, send) on one row, or on two: the field on its own row, and under it the plus at the left and the agent and send at the right.
private struct BoxRows: Layout {
    let twoRows: Bool

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 320
        let frames = place(width: width, subviews)
        return CGSize(width: width, height: frames.map { $0.maxY }.max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, place(width: bounds.width, subviews)) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }

    /// The frame of each subview, in the layout's own space.
    private func place(width: CGFloat, _ subviews: Subviews) -> [CGRect] {
        let plus = subviews[0].sizeThatFits(.unspecified), agent = subviews[2].sizeThatFits(.unspecified), send = subviews[3].sizeThatFits(.unspecified)
        if twoRows {
            let field = subviews[1].sizeThatFits(ProposedViewSize(width: width, height: nil))
            let rowHeight = max(plus.height, agent.height, send.height)
            let top = field.height
            let agentWidth = min(agent.width, max(0, width - plus.width - send.width))
            return [
                CGRect(x: 0, y: top + (rowHeight - plus.height) / 2, width: plus.width, height: plus.height),
                CGRect(x: 0, y: 0, width: width, height: field.height),
                CGRect(x: width - send.width - agentWidth, y: top + (rowHeight - agent.height) / 2, width: agentWidth, height: agent.height),
                CGRect(x: width - send.width, y: top + (rowHeight - send.height) / 2, width: send.width, height: send.height),
            ]
        }
        let fieldWidth = max(0, width - plus.width - agent.width - send.width)
        let field = subviews[1].sizeThatFits(ProposedViewSize(width: fieldWidth, height: nil))
        let height = max(plus.height, field.height, agent.height, send.height)
        func centered(_ size: CGSize, x: CGFloat) -> CGRect { CGRect(x: x, y: (height - size.height) / 2, width: size.width, height: size.height) }
        return [
            centered(plus, x: 0),
            centered(CGSize(width: fieldWidth, height: field.height), x: plus.width),
            centered(agent, x: plus.width + fieldWidth),
            centered(send, x: plus.width + fieldWidth + agent.width),
        ]
    }
}
