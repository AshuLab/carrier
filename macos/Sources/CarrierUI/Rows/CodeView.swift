import AppKit
import CarrierCore
import SwiftUI

/// The text of a file with its line numbers and the colours of code, a row at a time so only what is on screen is laid out. Lines wrap, or scroll sideways,
/// as the monospace settings say; the numbers show whatever they say. A selection stays within its line.
/// A line asked for (`focus`) is scrolled to the middle and drawn on a fill of the accent, which is asked for again each time `focus` changes.
/// With `select`, the number of a line is a button that selects it (⇧ goes on from the last one, as a range) and the lines of the `selection` are drawn on a fill of the accent; the keyboard,
/// once the text has it, moves the selection with the arrows (⇧ to extend), attaches it with Return and lets go of it with Escape, and a click on the text lets go of it too.
public struct CodeView: View {
    @Environment(\.pieceTheme) private var theme
    let lines: [CodeLine]
    let monospace: MonospaceSettings
    let focus: LineFocus?
    let selection: LineSelection?
    /// A click on a number: the line and whether ⇧ was held. Nil leaves the numbers as text and the lines unselectable.
    let select: ((Int, Bool) -> Void)?
    let move: ((LineStep, Bool) -> Void)?
    let clear: (() -> Void)?
    let confirm: (() -> Void)?
    @FocusState private var focused: Bool
    /// The selection was moved by a key: it is scrolled into view, which a click on a number that is on screen does not need.
    @State private var following = false

    public init(
        lines: [CodeLine], monospace: MonospaceSettings, focus: LineFocus? = nil, selection: LineSelection? = nil, select: ((Int, Bool) -> Void)? = nil,
        move: ((LineStep, Bool) -> Void)? = nil, clear: (() -> Void)? = nil, confirm: (() -> Void)? = nil
    ) {
        (self.lines, self.monospace, self.focus) = (lines, monospace, focus)
        (self.selection, self.select, self.move, self.clear, self.confirm) = (selection, select, move, clear, confirm)
    }

    private static let size: CGFloat = 11.5

    public var body: some View {
        let wrapped = monospace.wrapLongLines
        let font = monospace.font(Self.size)
        let widest = lines.last { $0.number != nil }?.number ?? 1
        // a monospaced font: the widest row is so many of its characters, after the numbers
        let columns = wrapped ? 0 : (lines.map(\.columns).max() ?? 0) + String(widest).count
        let widestRow = CGFloat(columns) * ("0" as NSString).size(withAttributes: [.font: font]).width + Tokens.Space.s12
        let marked = markedRows
        let chosen = selectedRows(of: lines, selection)
        GeometryReader { area in
            let room = max(area.size.width - Tokens.Space.s12 * 2, 0)
            ScrollViewReader { proxy in
                ScrollView(wrapped ? .vertical : [.vertical, .horizontal]) {
                    LazyVStack(alignment: .leading, spacing: monospace.lineHeight.extraSpacing(forSize: font.pointSize)) {
                        // every row as wide as the widest: a lazy stack would place each by the ones it has drawn so far
                        ForEach(lines) { line in
                            row(line, widest: widest, chosen: chosen.contains(line.id)).frame(width: max(room, widestRow), alignment: .leading)
                                .background(marked.contains(line.id) ? theme.accent.opacity(0.22) : chosen.contains(line.id) ? theme.accent.opacity(0.28) : Color.clear)
                        }
                    }
                    .padding(.horizontal, Tokens.Space.s12).padding(.vertical, Tokens.Space.s8)
                    .frame(minHeight: area.size.height, alignment: .topLeading)
                }
                .task(id: focus) {
                    if let first = marked.first { proxy.scrollTo(first, anchor: .center) }
                }
                .focusable(select != nil).focused($focused).focusEffectDisabled()
                .onKeyPress(keys: [.upArrow, .downArrow, .escape, .return]) { press in keyed(press) }
                .onChange(of: selection) {
                    defer { following = false }
                    if following, let head = selection?.head, let row = lines.first(where: { $0.number == head }) { proxy.scrollTo(row.id) }
                }
            }
        }
        .codeFont(Self.size)
    }

    /// The rows of the line asked for: its first row and the ones its length carried it on to. None when the text has no such line.
    private var markedRows: Range<Int> {
        guard let focus, let first = lines.firstIndex(where: { $0.number == focus.line }) else { return 0..<0 }
        let next = lines[(first + 1)...].firstIndex { $0.number != nil } ?? lines.count
        return first..<next
    }

    /// What the arrows, Return and Escape do once the text has the keyboard: they are the text's own (scrolling) unless a selection is there or ⇧ starts one.
    private func keyed(_ press: KeyPress) -> KeyPress.Result {
        guard select != nil else { return .ignored }
        let extending = press.modifiers.contains(.shift)
        switch press.key {
        case .escape, .return:
            guard selection != nil else { return .ignored }
            if press.key == .escape { clear?() } else { confirm?() }
        default:
            guard selection != nil || extending else { return .ignored }
            following = true
            move?(press.key == .upArrow ? .up : .down, extending)
        }
        return .handled
    }

    private func row(_ line: CodeLine, widest: Int, chosen: Bool) -> some View {
        HStack(alignment: .top, spacing: Tokens.Space.s12) {
            // the widest number sizes the column
            ZStack(alignment: .trailing) {
                Text(String(widest)).hidden()
                Text(line.number.map(String.init) ?? "")
            }
            .foregroundStyle(chosen ? .primary : .tertiary)
            .modifier(LineNumberButton(number: line.number, chosen: chosen, on: select != nil) { number, extending in
                focused = true
                select?(number, extending)
            })
            Text(text(line)).textSelection(.enabled)
                .fixedSize(horizontal: monospace.wrapLongLines == false, vertical: true)
                // a click on the text lets go of the lines, and gives the keyboard to the text
                .simultaneousGesture(TapGesture().onEnded {
                    guard select != nil else { return }
                    focused = true
                    clear?()
                })
        }
    }

    private func text(_ line: CodeLine) -> AttributedString {
        var out = AttributedString(line.tokens.isEmpty ? " " : "")
        for token in line.tokens {
            var piece = AttributedString(token.text)
            if let color = CodeBlockView.Role(token.kind).color { piece.foregroundColor = color }
            out.append(piece)
        }
        return out
    }
}

/// The number of a line as a button that selects it: ⇧-click goes on from the last line selected. VoiceOver says the line and has an action to select up to it.
private struct LineNumberButton: ViewModifier {
    let number: Int?
    let chosen: Bool
    let on: Bool
    let select: (Int, Bool) -> Void

    func body(content: Content) -> some View {
        if on, let number {
            Button { select(number, NSEvent.modifierFlags.contains(.shift)) } label: { content.contentShape(Rectangle()) }
                .buttonStyle(.plain).focusable(false)
                .accessibilityLabel(Copy.explorerLineSelect(number: number))
                .accessibilityAddTraits(chosen ? .isSelected : [])
                .accessibilityAction(named: Copy.explorerLineExtend(number: number)) { select(number, true) }
        } else {
            content.accessibilityHidden(true)
        }
    }
}
