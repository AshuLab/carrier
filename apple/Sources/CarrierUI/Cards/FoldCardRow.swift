#if os(macOS) // macOS only: it draws `SpinningRing`, an animation that waits for its iOS port (#2024)
import CarrierCore
import SwiftUI

/// The round node at the start of a row: what the step is, in the card's own colours.
public enum FoldNode: Equatable, Sendable {
    case icon(AppIcon)
    case thought
    case running
    case failed
}

/// How a row stands among the others of its card.
public enum FoldRowState: Equatable, Sendable {
    case normal
    /// What the agent works on now: a faint fill of the accent behind it.
    case live
    /// Done while others still go: quieter.
    case dimmed
    /// Its label and its mark are red.
    case failed
}

/// A row of what a `FoldCard` opens to. Four kinds, because the log has four: a call (`label`, what it is on, a short result), a thought (two lines of
/// words, the whole of them when the person taps), a step (a node and its words) and a task (what was handed to someone, with a `foldRowAccessory` before it).
/// A row opens to its `detail` when it has a `toggle`: panels of code, an answer. The detail starts at the column of the words.
public struct FoldCardRow<Detail: View>: View {
    public enum Kind: Equatable, Sendable {
        case call(label: String, subject: String)
        case thought(String)
        case step(String)
        case task(String)
    }

    let kind: Kind
    let node: FoldNode
    let result: String?
    let tone: FoldTone
    let state: FoldRowState
    let height: CGFloat
    let open: Bool
    let toggle: (() -> Void)?
    let detail: Detail
    private var accessory: AnyView?
    private var trailing: AnyView?
    @Environment(\.pieceTheme) private var theme

    public init(
        _ kind: Kind,
        node: FoldNode,
        result: String? = nil,
        tone: FoldTone = .quiet,
        state: FoldRowState = .normal,
        height: CGFloat = 26,
        open: Bool = false,
        toggle: (() -> Void)? = nil,
        @ViewBuilder detail: () -> Detail
    ) {
        (self.kind, self.node, self.result, self.tone, self.state) = (kind, node, result, tone, state)
        (self.height, self.open, self.toggle, self.detail) = (height, open, toggle, detail())
    }

    /// Before the words: a badge with the agent a task was handed to.
    public func foldRowAccessory<V: View>(@ViewBuilder _ view: () -> V) -> Self { var copy = self; copy.accessory = AnyView(view()); return copy }
    /// Between the words and the result: what a mark does not say enough of (Needs you).
    public func foldRowTrailing<V: View>(@ViewBuilder _ view: () -> V) -> Self { var copy = self; copy.trailing = AnyView(view()); return copy }

    private var failed: Bool { state == .failed }

    public var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.none) {
            if let toggle {
                Button(action: { withAnimation(.smooth(duration: 0.3), toggle) }) { line }.buttonStyle(.plain)
            } else {
                line
            }
            if Detail.self != EmptyView.self {
                Unfold(open: open) { detail.padding(.leading, Tokens.Space.s28).padding(.vertical, Tokens.Space.s6) }
            }
        }
        .opacity(state == .dimmed ? 0.55 : 1)
        .background { if state == .live { RoundedRectangle(cornerRadius: Tokens.Radius.control).fill(theme.accent.opacity(0.09)) } }
    }

    @ViewBuilder private var line: some View {
        switch kind {
        case .thought(let text):
            HStack(alignment: .top, spacing: Tokens.Space.s10) {
                nodeView
                Text(text).scaledFont(12.5).lineSpacing(2).foregroundStyle(.secondary).lineLimit(open ? nil : 2).multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, minHeight: LogMetrics.node, alignment: .topLeading)
            }
            .padding(.vertical, Tokens.Space.s6).contentShape(Rectangle())
        case .call(let label, let subject):
            HStack(spacing: Tokens.Space.s10) {
                nodeView
                Text(label).fontWeight(.medium)
                Text(subject).codeFont(12).lineLimit(1).truncationMode(.middle).frame(maxWidth: .infinity, alignment: .leading)
                tail
            }
            .scaledFont(12).foregroundStyle(failed ? AnyShapeStyle(Color.red) : AnyShapeStyle(.primary))
            .frame(height: height).contentShape(Rectangle())
        case .step(let text), .task(let text):
            HStack(spacing: Tokens.Space.s10) {
                nodeView
                if let accessory { accessory }
                Text(text).fontWeight(.medium).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                tail
            }
            .scaledFont(12).foregroundStyle(failed ? AnyShapeStyle(Color.red) : AnyShapeStyle(.primary))
            .frame(height: height).contentShape(Rectangle())
        }
    }

    /// What is at the right of a row: a word of the host's, its result, and the chevron in the same column as the card's own.
    private var tail: some View {
        HStack(spacing: Tokens.Space.s8) {
            if let trailing { trailing }
            if let result { Text(result).scaledFont(12).foregroundStyle(failed ? AnyShapeStyle(Color.red) : AnyShapeStyle(tone.color.opacity(tone == .quiet ? 1 : 1))).lineLimit(1).fixedSize() }
            CardChevron(open: open).opacity(toggle != nil && Detail.self != EmptyView.self ? 1 : 0)
        }
    }

    private var nodeView: some View {
        ZStack {
            Circle().fill(node == .thought ? Color.thought.opacity(0.24) : node == .failed || failed ? Color.red.opacity(0.18) : Color.primary.opacity(0.14))
            switch node {
            case .icon(let icon): Glyph(icon, size: LogMetrics.nodeGlyph, bold: true).foregroundStyle(failed ? Color.red : Color.primary.opacity(0.85))
            case .thought: Glyph(.sparkles, size: LogMetrics.nodeGlyph, bold: true).foregroundStyle(Color.thought)
            case .running: SpinningRing(diameter: 9, lineWidth: 1.3, color: .secondaryLabelColor)
            case .failed: Glyph(.close, size: LogMetrics.nodeGlyph, bold: true).foregroundStyle(Color.red)
            }
        }
        .frame(width: LogMetrics.node, height: LogMetrics.node)
        .accessibilityHidden(true)
    }
}

extension FoldCardRow where Detail == EmptyView {
    public init(
        _ kind: Kind,
        node: FoldNode,
        result: String? = nil,
        tone: FoldTone = .quiet,
        state: FoldRowState = .normal,
        height: CGFloat = 26
    ) {
        self.init(kind, node: node, result: result, tone: tone, state: state, height: height, open: false, toggle: nil) { EmptyView() }
    }
}
#endif
