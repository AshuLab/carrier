import CarrierCore
import SwiftUI

public struct PhoneMessageBox<Tray: View, Leading: View, Agent: View>: View {
    @Binding private var text: String
    private let placeholder: String
    private let canSend: Bool
    private let turn: SendTurn
    private let sending: Bool
    private let offline: Bool
    private let autofocus: Bool
    private let tray: Tray?
    private let grows: Bool
    private let send: () -> Void
    private let stop: () -> Void
    private let leading: Leading
    private let agent: (Bool) -> Agent

    @FocusState private var focused: Bool
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var expanded = false
    @State private var fieldHeight: CGFloat = 0
    @State private var lineHeight: CGFloat = 0
    @State private var wordsWidth: CGFloat = 0
    @State private var oneRowWidth: CGFloat = 0

    public init(
        text: Binding<String>, placeholder: String, canSend: Bool, turn: SendTurn = SendTurn(), offline: Bool = false, autofocus: Bool = false, tray: Tray?,
        send: @escaping () -> Void, stop: @escaping () -> Void, @ViewBuilder plus: () -> Leading, @ViewBuilder agent: @escaping (_ twoRows: Bool) -> Agent
    ) {
        (_text, self.placeholder, self.canSend, self.turn, sending, self.offline, self.autofocus) = (text, placeholder, canSend, turn, false, offline, autofocus)
        (self.tray, grows, self.send, self.stop, leading, self.agent) = (tray, true, send, stop, plus(), agent)
    }

    public init(
        text: Binding<String>, placeholder: String, canSend: Bool, sending: Bool = false, autofocus: Bool = false,
        send: @escaping () -> Void, @ViewBuilder chips: () -> Leading
    ) where Tray == EmptyView, Agent == EmptyView {
        (_text, self.placeholder, self.canSend, turn, self.sending, offline, self.autofocus) = (text, placeholder, canSend, SendTurn(), sending, false, autofocus)
        (tray, grows, self.send, stop, leading, agent) = (nil, false, send, {}, chips(), { _ in EmptyView() })
    }

    private var wraps: Bool { (lineHeight > 0 && fieldHeight > lineHeight * 1.5) || (oneRowWidth > 0 && wordsWidth > oneRowWidth - Tokens.Space.s20 - Tokens.Space.s4) }
    private var twoRows: Bool { grows == false || expanded || typeSize.isAccessibilitySize || tray != nil }

    private var fieldInsets: EdgeInsets {
        let side = grows ? Tokens.Space.s10 : Tokens.Space.s6
        let top = grows && twoRows ? Tokens.Space.s14 : Tokens.Space.s6
        let bottom = grows ? (twoRows ? Tokens.Space.s10 : Tokens.Space.s6) : Tokens.Space.s2
        return EdgeInsets(top: top, leading: side, bottom: bottom, trailing: side)
    }

    private var surfaceInsets: EdgeInsets {
        guard grows else { return EdgeInsets(top: Tokens.Space.s8, leading: Tokens.Space.s10, bottom: Tokens.Space.s6, trailing: Tokens.Space.s10) }
        return EdgeInsets(top: Tokens.Space.s2, leading: Tokens.Space.s6, bottom: twoRows ? Tokens.Space.s6 : Tokens.Space.s2, trailing: Tokens.Space.s6)
    }

    public var body: some View {
        VStack(spacing: .zero) {
            if let tray { tray.padding(.top, Tokens.Space.s6) }
            BoxRows(twoRows: twoRows, gap: grows ? 0 : Tokens.Space.s16) {
                HStack(spacing: Tokens.Space.s6) { leading }
                field
                ZStack { agent(twoRows) }
                SendButton(turn: turn, written: tray != nil || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false, canSend: canSend, sending: sending, send: send, stop: stop).disabled(offline).opacity(offline ? 0.4 : 1)
            }
        }
        .composerSurface(padding: surfaceInsets)
        .padding(.horizontal, Tokens.Space.s12).padding(.bottom, Tokens.Space.s6)
        .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: twoRows)
        .onAppear { if autofocus { focused = true }; refresh() }
        .onChange(of: text) { refresh() }
        .onChange(of: wraps) { refresh() }
    }

    private var field: some View {
        TextField(placeholder, text: $text, axis: .vertical)
            .textFieldStyle(.plain)
            .lineLimit(1...8)
            .scaledFont(17)
            .focused($focused)
            .background(alignment: .topLeading) {
                Text(" ").scaledFont(17).opacity(0).accessibilityHidden(true).onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { lineHeight = $0 }
            }
            .background(alignment: .topLeading) {
                Text(String(text.prefix(300))).scaledFont(17).fixedSize().opacity(0).accessibilityHidden(true)
                    .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { wordsWidth = $0 }
            }
            .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { fieldHeight = $0 }
            .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { if twoRows == false { oneRowWidth = $0 } }
            .padding(fieldInsets)
            .accessibilityLabel(placeholder)
    }

    private func refresh() {
        expanded = messageBoxExpanded(was: expanded, text: text, wraps: wraps, largeText: false)
    }
}

private struct BoxRows: Layout {
    let twoRows: Bool
    let gap: CGFloat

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

    private func place(width: CGFloat, _ subviews: Subviews) -> [CGRect] {
        let agent = subviews[2].sizeThatFits(.unspecified), send = subviews[3].sizeThatFits(.unspecified)
        if twoRows {
            let leading = subviews[0].sizeThatFits(ProposedViewSize(width: max(0, width - send.width - gap), height: nil))
            let field = subviews[1].sizeThatFits(ProposedViewSize(width: width, height: nil))
            let rowHeight = max(leading.height, agent.height, send.height)
            let top = field.height
            let agentWidth = min(agent.width, max(0, width - leading.width - send.width))
            return [
                CGRect(x: 0, y: top + (rowHeight - leading.height) / 2, width: leading.width, height: leading.height),
                CGRect(x: 0, y: 0, width: width, height: field.height),
                CGRect(x: width - send.width - agentWidth, y: top + (rowHeight - agent.height) / 2, width: agentWidth, height: agent.height),
                CGRect(x: width - send.width, y: top + (rowHeight - send.height) / 2, width: send.width, height: send.height),
            ]
        }
        let leading = subviews[0].sizeThatFits(.unspecified)
        let fieldWidth = max(0, width - leading.width - agent.width - send.width)
        let field = subviews[1].sizeThatFits(ProposedViewSize(width: fieldWidth, height: nil))
        let height = max(leading.height, field.height, agent.height, send.height)
        func centered(_ size: CGSize, x: CGFloat) -> CGRect { CGRect(x: x, y: (height - size.height) / 2, width: size.width, height: size.height) }
        return [
            centered(leading, x: 0),
            centered(CGSize(width: fieldWidth, height: field.height), x: leading.width),
            centered(agent, x: leading.width + fieldWidth),
            centered(send, x: leading.width + fieldWidth + agent.width),
        ]
    }
}
