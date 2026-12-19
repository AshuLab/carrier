import CarrierCore
import SwiftUI

/// Where the conversation was cut, in the feed: a fine line across and on it a glass capsule with what happened and, after it, what that came to (tokens freed, the sizes
/// before and after) or the way out (Continue, Try again); under it, quieter, what that means. The agent's context cut (`/clear`, `/compact`), a turn the person stopped, a
/// turn that failed, a lost conversation and the start of a fork are all this, and it reads like `AgentSwitchDivider`.
public struct ContextCutDivider: View {
    @Environment(\.pieceTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.textScale) private var textScale
    /// The mark and the line of the title grow with the phone's text size, as the words do.
    @ScaledMetric(relativeTo: .body) private var markSide: CGFloat = 12
    @ScaledMetric(relativeTo: .body) private var titleLine: CGFloat = 15
    let glyph: AppIcon
    let title: String
    /// What the capsule says beside its title, each after a thin bar.
    var notes: [String] = []
    var detail: String?
    /// The colour of the mark; the accent when nil. Red colours the title too.
    var tint: Color?
    /// The way out, inside the capsule. Pressed, it sends at once and turns into a spinner while a light runs out along the lines; it is gone when the conversation goes on.
    var action: CutAction?
    /// A failed turn's raw error: out of sight until the arrow in the capsule opens it under the line, in a code block with its Copy.
    var error: String?
    /// The code block the error opens in (the area's own: its Copy and its folds are the area's), given the error's text.
    var errorBlock: ((String) -> AnyView)?
    /// Whether it happened just now: it comes in (`CutEntrance`). One of the history is simply there.
    var arrives = false
    /// The way out that was pressed: its spinner stays at least while the light runs, though what it asked for was sent at once and the row may stop offering it before.
    @State private var pressed: CutAction?
    @State private var lit = false
    /// What the feed row keeps, so the error stays open when the row leaves the lazy list and comes back; nil where the divider is shown alone.
    var rowState: FeedRowState?
    @State private var local = FeedRowState()
    @State private var swept = false

    public init(glyph: AppIcon, title: String, notes: [String] = [], detail: String? = nil, tint: Color? = nil, action: CutAction? = nil, error: String? = nil, errorBlock: ((String) -> AnyView)? = nil, arrives: Bool = false, rowState: FeedRowState? = nil) {
        self.glyph = glyph
        self.title = title
        self.notes = notes
        self.detail = detail
        self.tint = tint
        self.action = action
        self.error = error
        self.errorBlock = errorBlock
        self.arrives = arrives
        self.rowState = rowState
    }

    private var held: FeedRowState { rowState ?? local }
    private var open: Bool { held.opened }
    private var offered: CutAction? { action ?? (lit ? pressed : nil) }

    public var body: some View {
        VStack(spacing: Tokens.Space.s8) {
            HStack(spacing: Tokens.Space.s12) {
                line(grows: .trailing)
                // its words are read before the lines on its sides grow
                capsule.modifier(CutEntrance.Capsule(arrives: arrives)).layoutPriority(1)
                line(grows: .leading)
            }
            if let detail { quiet(detail) }
            if open, let error, let errorBlock { errorBlock(error).transition(.opacity) }
        }
        .padding(.vertical, Tokens.Space.s6)
        .animation(reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.85), value: offered == nil)
        .onChange(of: offered == nil) { _, gone in if gone { pressed = nil } }
        .accessibilityElement(children: .contain)
    }

    private var capsule: some View {
        HStack(spacing: Tokens.Space.s10) {
            words
                .accessibilityElement(children: .combine)
            if let offered {
                bar
                Button {
                    pressed = offered
                    lit = true
                    offered.run()
                    Task {
                        try? await Task.sleep(for: .milliseconds(1300))
                        lit = false
                    }
                } label: {
                    if pressed != nil {
                        SpinningRing(diameter: 11, lineWidth: 1.6, color: .secondaryLabelColor).fingerTall()
                    } else {
                        HStack(spacing: Tokens.Space.s5) {
                            Glyph(offered.glyph, size: 10)
                            Text(offered.title).scaledFont(12, weight: .semibold)
                        }
                        .foregroundStyle(theme.accent)
                        .fingerTall()
                    }
                }
                .buttonStyle(.plain).disabled(pressed != nil).accessibilityLabel(offered.title)
                .transition(.opacity.combined(with: .scale(scale: 0.5)))
            }
            if error != nil {
                bar
                Button { withAnimation(reduceMotion ? nil : .smooth(duration: 0.3)) { held.opened.toggle() } } label: {
                    Glyph(open ? .chevronUp : .chevronDown, size: 10).foregroundStyle(.secondary).frame(width: 14, height: 14).fingerSquare()
                }
                .buttonStyle(.plain).help(Copy.chatErrorDetails()).accessibilityLabel(Copy.chatErrorDetails())
            }
        }
        .padding(.horizontal, Tokens.Space.s14).padding(.vertical, capsuleRise)
        .glassSurface(.regular, flat: Color.primary.opacity(0.07), in: Capsule())
        .animation(reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.85), value: pressed != nil)
    }

    #if os(iOS)
    /// A button in the capsule is a finger tall (44 pt) and is the capsule's height: the capsule has no more room of its own above and below it.
    private var capsuleRise: CGFloat { offered != nil || error != nil ? 0 : Tokens.Space.s6 }
    #else
    private let capsuleRise = Tokens.Space.s6
    #endif

    private var titleText: some View {
        Text(title).scaledFont(12, weight: .semibold).foregroundStyle(tint == .red ? Color.red : Color.primary)
    }

    private var mark: some View { Glyph(glyph, size: markSide).foregroundStyle(tint ?? theme.accent).accessibilityHidden(true) }

    /// The title and its notes on one line; on the phone, when they do not fit, the notes go under the title instead of being cut.
    @ViewBuilder private var words: some View {
        let line = HStack(spacing: Tokens.Space.s10) {
            mark
            titleText.lineLimit(1)
            ForEach(notes, id: \.self) { note in
                bar
                Text(note).scaledFont(11.5).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        #if os(iOS)
        ViewThatFits(in: .horizontal) {
            line
            HStack(alignment: .top, spacing: Tokens.Space.s10) {
                // centered on the title's line, not on the whole of them
                mark.frame(height: textScale.size(titleLine))
                VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                    titleText
                    ForEach(notes, id: \.self) { note in
                        Text(note).scaledFont(11.5).foregroundStyle(.secondary)
                    }
                }
            }
        }
        #else
        line
        #endif
    }

    private var bar: some View { Rectangle().fill(Color.primary.opacity(0.2)).frame(width: 1, height: markSide).accessibilityHidden(true) }

    private func quiet(_ text: String) -> some View {
        Text(text).scaledFont(11.5).foregroundStyle(.secondary).multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true).textSelection(.enabled).padding(.horizontal, Tokens.Space.s24)
    }

    /// A line that, once the way out is pressed, carries a light twice from the capsule to the edge.
    private func line(grows anchor: UnitPoint) -> some View {
        let outward: CGFloat = anchor == .leading ? 1 : -1
        return Rectangle().fill(Color.primary.opacity(0.12)).frame(height: 1)
            .overlay {
                if lit, reduceMotion == false {
                    GeometryReader { room in
                        LinearGradient(colors: [.clear, theme.accent, .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: room.size.width * 0.4)
                            .frame(maxWidth: .infinity, alignment: anchor == .leading ? .leading : .trailing)
                            .offset(x: outward * room.size.width * (swept ? 1 : -0.4))
                    }
                    .clipped()
                    .onAppear { withAnimation(.easeInOut(duration: 0.65).repeatCount(2, autoreverses: false)) { swept = true } }
                    .onDisappear { swept = false }
                }
            }
            .modifier(CutEntrance.Line(arrives: arrives, anchor: anchor))
    }
}

/// The way out a cut offers.
public struct CutAction {
    let glyph: AppIcon
    let title: String
    let run: () -> Void

    public init(glyph: AppIcon, title: String, run: @escaping () -> Void) {
        self.glyph = glyph
        self.title = title
        self.run = run
    }
}
