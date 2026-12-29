import CarrierCore
import SwiftUI

public struct PhoneMessageBox<Tray: View, Leading: View, Agent: View>: View {
    @Binding private var text: String
    @Binding private var selection: TextSelection?
    private let placeholder: String
    private let canSend: Bool
    private let turn: SendTurn
    private let sending: Bool
    private let sendHelp: String
    private let offline: Bool
    private let autofocus: Bool
    private let tray: Tray?
    private let tall: Bool
    private let onFocus: (Bool) -> Void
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
        text: Binding<String>, selection: Binding<TextSelection?>, placeholder: String, canSend: Bool, turn: SendTurn = SendTurn(), sending: Bool = false, sendHelp: String = "", offline: Bool = false, autofocus: Bool = false, tall: Bool = false, tray: Tray?, onFocus: @escaping (Bool) -> Void = { _ in },
        send: @escaping () -> Void, stop: @escaping () -> Void, @ViewBuilder plus: () -> Leading, @ViewBuilder agent: @escaping (_ twoRows: Bool) -> Agent
    ) {
        (_text, self.placeholder, self.canSend, self.turn, self.sending, self.offline, self.autofocus) = (text, placeholder, canSend, turn, sending, offline, autofocus)
        _selection = selection
        self.sendHelp = sendHelp
        self.onFocus = onFocus
        (self.tall, self.tray, self.send, self.stop, leading, self.agent) = (tall, tray, send, stop, plus(), agent)
    }

    private var wraps: Bool { (lineHeight > 0 && fieldHeight > lineHeight * 1.5) || (oneRowWidth > 0 && wordsWidth > oneRowWidth - Tokens.Space.s20 - Tokens.Space.s4) }
    #if os(iOS)
    @Environment(\.verticalSizeClass) private var verticalSize
    private var roomForTall: Bool { verticalSize != .compact }
    #else
    private var roomForTall: Bool { true }
    #endif

    private var twoRows: Bool { (tall && roomForTall) || expanded || typeSize.isAccessibilitySize || tray != nil }

    private var fieldInsets: EdgeInsets {
        EdgeInsets(top: twoRows ? Tokens.Space.s14 : Tokens.Space.s6, leading: Tokens.Space.s10, bottom: twoRows ? Tokens.Space.s10 : Tokens.Space.s6, trailing: Tokens.Space.s10)
    }

    private var surfaceInsets: EdgeInsets {
        EdgeInsets(top: Tokens.Space.s2, leading: Tokens.Space.s6, bottom: twoRows ? Tokens.Space.s6 : Tokens.Space.s2, trailing: Tokens.Space.s6)
    }

    public var body: some View {
        VStack(spacing: .zero) {
            if let tray { tray.padding(.top, Tokens.Space.s6) }
            BoxRows(twoRows: twoRows) {
                ZStack { leading }
                field
                ZStack { agent(twoRows) }
                SendButton(turn: turn, written: tray != nil || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false, canSend: canSend, sending: sending, sendHelp: sendHelp, send: send, stop: stop).disabled(offline).opacity(offline ? 0.4 : 1)
            }
        }
        .composerSurface(padding: surfaceInsets)
        .padding(.horizontal, Tokens.Space.s12).padding(.bottom, Tokens.Space.s6)
        .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: twoRows)
        .onAppear { if autofocus { focused = true }; refresh() }
        .onChange(of: text) { refresh() }
        .onChange(of: focused) { onFocus(focused) }
        .onChange(of: wraps) { refresh() }
    }

    private var field: some View {
        TextField(placeholder, text: $text, selection: $selection, axis: .vertical)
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
            let leading = subviews[0].sizeThatFits(.unspecified)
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
