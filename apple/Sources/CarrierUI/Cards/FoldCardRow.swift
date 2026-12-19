import CarrierCore
import SwiftUI

/// The round node at the start of a row: what the step is, in the card's own colours.
public enum FoldNode: Equatable, Sendable {
    case icon(AppIcon)
    case thought
    case running
    case failed
}

/// A row of what a `FoldCard` opens to. Three kinds, because the log has three: a call (`label`, what it is on, a short result), a thought (two lines of
/// words, the whole of them when the person taps) and a step (a node and its words). A row opens to its `detail` when it has a `toggle`: panels of code,
/// the progress of a step. The detail starts at the column of the words. `failed` makes its words and its node red.
public struct FoldCardRow<Detail: View>: View {
    public enum Kind: Equatable, Sendable {
        case call(label: String, subject: String)
        case thought(String)
        case step(String)
    }

    let kind: Kind
    let node: FoldNode
    let result: String?
    let failed: Bool
    let open: Bool
    let toggle: (() -> Void)?
    let spoken: String?
    let detail: Detail
    private var subject: AnyView?
    private var rowAction: (name: String, perform: () -> Void)?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    #if os(iOS)
    @Environment(\.dynamicTypeSize) private var dynamicType
    #endif

    public init(
        _ kind: Kind,
        node: FoldNode,
        result: String? = nil,
        failed: Bool = false,
        spoken: String? = nil,
        open: Bool = false,
        toggle: (() -> Void)? = nil,
        @ViewBuilder detail: () -> Detail
    ) {
        (self.kind, self.node, self.result, self.failed) = (kind, node, result, failed)
        (self.open, self.toggle, self.spoken, self.detail) = (open, toggle, spoken, detail())
    }

    /// A named action of the row for VoiceOver (Open session), for what a link inside it does.
    public func foldRowAction(_ name: String, perform: @escaping () -> Void) -> Self { var copy = self; copy.rowAction = (name, perform); return copy }

    /// In the place of what a call is on: a link, when the subject is a session.
    public func foldRowSubject<V: View>(@ViewBuilder _ view: () -> V) -> Self { var copy = self; copy.subject = AnyView(view()); return copy }

    public var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.none) {
            row
            if Detail.self != EmptyView.self {
                Unfold(open: open) { VStack(alignment: .leading, spacing: Tokens.Space.none) { detail }.padding(.leading, Tokens.Space.s28).padding(.vertical, Tokens.Space.s6) }
            }
        }
    }

    /// A row that opens is a button, but a thought is the one whose words can be selected, so it takes the tap and says it is a button.
    @ViewBuilder private var row: some View {
        if let toggle {
            let flip = { withAnimation(reduceMotion ? nil : .smooth(duration: 0.3), toggle) }
            if case .thought = kind {
                line.textSelection(.enabled).onTapGesture(perform: flip)
                    .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton).modifier(Said(spoken: spoken))
            } else {
                Button(action: flip) { line }.buttonStyle(.plain)
                    .modifier(Said(spoken: spoken))
                    .modifier(Acting(action: rowAction))
                    .accessibilityValue(Detail.self == EmptyView.self ? "" : (open ? Copy.chatReachOpened() : Copy.chatReachFolded()))
            }
        } else {
            // nothing to open: plain words for VoiceOver, not a button that does nothing
            if let spoken { line.accessibilityElement(children: .ignore).accessibilityLabel(spoken) } else { line }
        }
    }

    @ViewBuilder private var line: some View {
        switch kind {
        case .thought(let text):
            HStack(alignment: .top, spacing: Tokens.Space.s10) {
                nodeView
                Text(text).foldFont(12.5).lineSpacing(2).foregroundStyle(.secondary).lineLimit(open ? nil : 2).multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, minHeight: LogMetrics.node, alignment: .topLeading)
            }
            .padding(.vertical, Tokens.Space.s6).contentShape(Rectangle())
        case .call(let label, let subject):
            #if os(iOS) // iOS only: at the largest text sizes the subject and the result do not share a row, or they run into each other
            if dynamicType.isAccessibilitySize { tallCall(label: label, subject: subject) } else { call(label: label, subject: subject) }
            #else
            call(label: label, subject: subject)
            #endif
        case .step(let text):
            HStack(spacing: Tokens.Space.s10) {
                nodeView
                Text(text).fontWeight(.medium).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                tail
            }
            .foldFont(12).foregroundStyle(failed ? AnyShapeStyle(Color.red) : AnyShapeStyle(.primary))
            .foldHeight(Self.height).contentShape(Rectangle())
        }
    }

    #if os(iOS)
    /// A call at the largest text sizes: what it is and the chevron, then what it is on in two lines at most, then its result.
    private func tallCall(label: String, subject: String) -> some View {
        HStack(alignment: .top, spacing: Tokens.Space.s10) {
            nodeView
            VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                Text(label).fontWeight(.medium)
                if let custom = self.subject { custom } else if subject.isEmpty == false { Text(subject).foldCode(12).lineLimit(2).truncationMode(.middle).frame(maxWidth: .infinity, alignment: .leading) }
                if let result, result.isEmpty == false { Text(result).foregroundStyle(failed ? AnyShapeStyle(Color.red) : AnyShapeStyle(.secondary)) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            CardChevron(open: open).opacity(toggle != nil && Detail.self != EmptyView.self ? 1 : 0)
        }
        .foldFont(12).foregroundStyle(failed ? AnyShapeStyle(Color.red) : AnyShapeStyle(.primary))
        .foldHeight(Self.height).contentShape(Rectangle())
    }
    #endif

    private func call(label: String, subject: String) -> some View {
        HStack(spacing: Tokens.Space.s10) {
            nodeView
            #if os(iOS) // iOS only: what the call is never breaks in two, the words after it give way
            Text(label).fontWeight(.medium).lineLimit(1).fixedSize()
            #else
            Text(label).fontWeight(.medium)
            #endif
            if let custom = self.subject { custom } else { Text(subject).foldCode(12).lineLimit(1).truncationMode(.middle).frame(maxWidth: .infinity, alignment: .leading) }
            tail
        }
        .foldFont(12).foregroundStyle(failed ? AnyShapeStyle(Color.red) : AnyShapeStyle(.primary))
        .foldHeight(Self.height).contentShape(Rectangle())
    }

    private static var height: CGFloat { FoldMetrics.row }
    private static var resultColumn: CGFloat { 44 }

    /// What is at the right of a row: its result, and the chevron in the same column as the card's own.
    private var tail: some View {
        HStack(spacing: Tokens.Space.s8) {
            // the column is there before the result is, so the words are cut at the same place whether or not it shows
            #if os(iOS) // iOS only: a result that is words (a search's first line) is cut at a width, or it runs over what the call is on
            Text(result ?? "").foldFont(12).foregroundStyle(failed ? AnyShapeStyle(Color.red) : AnyShapeStyle(.secondary)).lineLimit(1).truncationMode(.tail).frame(minWidth: Self.resultColumn, maxWidth: 96, alignment: .trailing).fixedSize(horizontal: true, vertical: false)
            #else
            Text(result ?? "").foldFont(12).foregroundStyle(failed ? AnyShapeStyle(Color.red) : AnyShapeStyle(.secondary)).lineLimit(1).fixedSize().frame(minWidth: Self.resultColumn, alignment: .trailing)
            #endif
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
        failed: Bool = false
    ) {
        self.init(kind, node: node, result: result, failed: failed, open: false, toggle: nil) { EmptyView() }
    }
}

/// What VoiceOver reads for a row, when the caller says it: otherwise the words of the row are read as they are.
private struct Said: ViewModifier {
    let spoken: String?

    @ViewBuilder func body(content: Content) -> some View {
        if let spoken { content.accessibilityLabel(spoken) } else { content }
    }
}

/// The one named action a row has, for VoiceOver.
private struct Acting: ViewModifier {
    let action: (name: String, perform: () -> Void)?

    @ViewBuilder func body(content: Content) -> some View {
        if let action { content.accessibilityAction(named: action.name, action.perform) } else { content }
    }
}
