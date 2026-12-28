import CarrierCore
import SwiftUI

/// A card of the feed made of one 30 pt line that folds and opens what is under it: the tool group, a delegation, the preparation of a session, a
/// result. It is a `.workCard()`; the line is the whole button; the content comes in with `Unfold`.
///
/// The line has its parts in a fixed order, so that no card draws them its own way: the lead (`status`), the title, an accessory (avatars, a badge), the
/// summary ("8 steps"), the alert ("1 failed", in red), then at the right either the time or a `foldTrailing` view (a Cancel button) and the chevron.
/// Open or folded is the owner's (`open`, `toggle`): a lazy feed recycles its rows, so a `@State` here would be lost. `toggle` only changes it; the
/// animation is made here, where the change is, so what is under the card moves in the same transaction.
///
/// With `live` the card is one that works: its edge glows (an arc goes round, amber and breathing while it waits for the person, red when it errs),
/// its words roll when `titleKey` changes, and when the run ends the glow fades, the tick bounces and gives its place back (`FoldFinish`).
/// A live card is folded unless its owner says otherwise: all of that happens on its one line.
public struct FoldCard<Content: View>: View {
    let label: String
    let open: Bool
    let foldable: Bool
    let toggle: () -> Void
    let status: FoldStatus
    let summary: String?
    let alert: String?
    let time: FoldTime?
    let live: FoldLive?
    let titleKey: String?
    /// The time the timers read instead of the clock; a test sets it.
    let clock: Date?
    private let titleText: String?
    private let titleView: AnyView?
    let content: Content
    private var accessory: AnyView?
    private var trailing: AnyView?
    private var footer: AnyView?
    private var action: AnyView?
    private var opensHint: String?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    #if os(iOS)
    @Environment(\.dynamicTypeSize) private var dynamicType
    #endif
    /// What the lead shows once the run is not live and the caller gives no status: a tick for a moment, a red mark, nothing.
    @State private var finished = FoldStatus.none
    @State private var glowing = false
    /// The last `live` seen, for the glow that fades after it ends.
    @State private var last = FoldLive()

    /// `label` is what VoiceOver reads for the line, with Opened or Folded as its value. `titleKey` changes when the words are another thing
    /// (what the agent does now): they roll then.
    public init(
        label: String,
        open: Bool,
        foldable: Bool = true,
        toggle: @escaping () -> Void,
        status: FoldStatus = .none,
        summary: String? = nil,
        alert: String? = nil,
        time: FoldTime? = nil,
        live: FoldLive? = nil,
        titleKey: String? = nil,
        clock: Date? = nil,
        title: String,
        @ViewBuilder content: () -> Content
    ) {
        (self.label, self.open, self.foldable, self.toggle) = (label, open, foldable, toggle)
        (self.status, self.summary, self.alert, self.time, self.live, self.titleKey, self.clock) = (status, summary, alert, time, live, titleKey ?? title, clock)
        (titleText, titleView, self.content) = (title, nil, content())
    }

    /// The words are a view of the caller's (a kind chip and what it does); `titleKey` says when they are another.
    public init<Title: View>(
        label: String,
        open: Bool,
        foldable: Bool = true,
        toggle: @escaping () -> Void,
        status: FoldStatus = .none,
        summary: String? = nil,
        alert: String? = nil,
        time: FoldTime? = nil,
        live: FoldLive? = nil,
        titleKey: String,
        clock: Date? = nil,
        @ViewBuilder titleView: () -> Title,
        @ViewBuilder content: () -> Content
    ) {
        (self.label, self.open, self.foldable, self.toggle) = (label, open, foldable, toggle)
        (self.status, self.summary, self.alert, self.time, self.live, self.titleKey, self.clock) = (status, summary, alert, time, live, titleKey, clock)
        (titleText, self.titleView, self.content) = (nil, AnyView(titleView()), content())
    }

    public func foldAccessory<V: View>(@ViewBuilder _ view: () -> V) -> Self { var copy = self; copy.accessory = AnyView(view()); return copy }
    /// In the place of the time: a Cancel button.
    public func foldTrailing<V: View>(@ViewBuilder _ view: () -> V) -> Self { var copy = self; copy.trailing = AnyView(view()); return copy }
    /// Under the content, inside the card, and there while the card is folded: a notice, a reason in red, Try again.
    public func foldFooter<V: View>(@ViewBuilder _ view: () -> V) -> Self { var copy = self; copy.footer = AnyView(view()); return copy }
    /// At the right of the line, beside the button that folds and not inside it: a button of its own (Cancel, the arrow that opens the session).
    /// A card that never unfolds, whose line opens something else: `hint` says what, and there is no Folded value.
    public func foldOpens(_ hint: String) -> Self { var copy = self; copy.opensHint = hint; return copy }
    public func foldAction<V: View>(@ViewBuilder _ view: () -> V) -> Self { var copy = self; copy.action = AnyView(view()); return copy }

    private var lead: FoldStatus {
        if let live { return live.lead(status) }
        return status != .none ? status : finished
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.none) {
            HStack(spacing: Tokens.Space.s10) {
                // with nothing to open it is words for VoiceOver, not a dimmed button; it stays a Button for the view's sake, so the line is the same one when the first step arrives
                Button(action: foldable ? toggle : {}) { line }
                    .buttonStyle(.plain)
                    .accessibilityRemoveTraits(foldable ? [] : .isButton)
                    .accessibilityLabel(label)
                    .accessibilityValue(foldable && opensHint == nil ? (open ? Copy.chatReachOpened() : Copy.chatReachFolded()) : "")
                    .accessibilityHint(opensHint ?? "")
                if let action { action }
            }
            Unfold(open: open) {
                // the rows are one block, whatever the caller put in `content` (a layout places only the first child it is given)
                VStack(alignment: .leading, spacing: Tokens.Space.none) { content }.padding(.bottom, footer == nil ? Tokens.Space.s8 : Tokens.Space.none)
            }
            if let footer { footer.padding(.bottom, Tokens.Space.s8) }
        }
        .padding(.horizontal, Tokens.Space.s10)
        .workCard()
        .overlay { if glowing { glow } }
        .animation(.easeOut(duration: 0.5), value: live != nil)
        .onChange(of: live != nil, initial: true) { was, now in finish(was: was, now: now) }
        .onChange(of: live) { if let live { last = live } }
    }

    // MARK: the line

    @ViewBuilder private var line: some View {
        #if os(iOS) // iOS only: at the largest text sizes the line has no room for all its parts in one row
        if dynamicType.isAccessibilitySize { tallLine(compact: false) }
        // what failed is never faded away: when it does not fit beside the rest, the card counts on a second row
        else if alert != nil { ViewThatFits(in: .horizontal) { naturalLine; tallLine(compact: true) } }
        else { wideLine }
        #else
        wideLine
        #endif
    }

    #if os(iOS)
    /// The line when all of it fits in one row; when it does not, `tallLine` gives each part its room (the phone does not fade away what failed).
    private var naturalLine: some View {
        HStack(spacing: Tokens.Space.s10) {
            left.fixedSize(horizontal: true, vertical: false)
            Spacer(minLength: Tokens.Space.none)
            HStack(spacing: Tokens.Space.s8) {
                if let trailing { trailing } else if let time { timeView(time) }
                CardChevron(open: open).opacity(foldable ? 1 : 0)
            }
            .fixedSize()
        }
        .foldFont(12, weight: .medium).monospacedDigit()
        .foldHeight(FoldMetrics.line)
        .contentShape(Rectangle())
        .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: titleKey)
        .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: lead)
    }

    /// The line when the text is too big for one row: the lead, the title and the time and chevron on top, and under them what the card counts (its kinds of step, its summary, what failed), each in a row of its own so none is cut away.
    private func tallLine(compact: Bool) -> some View {
        HStack(alignment: .top, spacing: Tokens.Space.s10) {
            VStack(alignment: .leading, spacing: Tokens.Space.s4) {
                HStack(spacing: Tokens.Space.s10) {
                    if lead != .none { FoldStatusMark(status: lead).transition(.scale(scale: 0.5).combined(with: .opacity)) }
                    ZStack(alignment: .leading) {
                        words.id(titleKey).transition(.opacity)
                    }
                    .clipped()
                }
                if compact {
                    HStack(spacing: Tokens.Space.s10) {
                        if let accessory { accessory }
                        if let summary { Text(summary).foldFont(12.5).foregroundStyle(.secondary).lineLimit(1) }
                        if let alert { Text(alert).foldFont(12.5).foregroundStyle(.red).lineLimit(1) }
                    }
                } else {
                    if let accessory { accessory.frame(maxWidth: .infinity, alignment: .leading) }
                    if let summary { Text(summary).foldFont(12.5).foregroundStyle(.secondary) }
                    if let alert { Text(alert).foldFont(12.5).foregroundStyle(.red) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: Tokens.Space.s4) {
                CardChevron(open: open).opacity(foldable ? 1 : 0)
                if let trailing { trailing } else if let time { timeView(time) }
            }
            .fixedSize()
        }
        .foldFont(12, weight: .medium).monospacedDigit()
        .foldHeight(FoldMetrics.line)
        .contentShape(Rectangle())
        .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: titleKey)
        .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: lead)
    }
    #endif

    private var wideLine: some View {
        HStack(spacing: Tokens.Space.s10) {
            // what does not fit fades out at the edge of its room instead of pushing the right side, which never moves or shrinks
            Color.clear.frame(maxWidth: .infinity).overlay(alignment: .leading) { left.fixedSize(horizontal: true, vertical: false) }
                .clipped()
                .mask { HStack(spacing: Tokens.Space.none) { Rectangle(); LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: 28) } }
            HStack(spacing: Tokens.Space.s8) {
                if let trailing { trailing } else if let time { timeView(time) }
                CardChevron(open: open).opacity(foldable ? 1 : 0)
            }
            .fixedSize()
        }
        .foldFont(12, weight: .medium).monospacedDigit()
        .foldHeight(FoldMetrics.line)
        .contentShape(Rectangle())
        .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: titleKey)
        .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: lead)
    }

    private var left: some View {
        HStack(spacing: Tokens.Space.s10) {
            if lead != .none { FoldStatusMark(status: lead).transition(.scale(scale: 0.5).combined(with: .opacity)) }
            // the words roll up when their key changes: the new ones come in from below, the old ones leave above
            ZStack(alignment: .leading) {
                words.id(titleKey).transition(reduceMotion ? .opacity : .asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity), removal: .move(edge: .top).combined(with: .opacity)))
            }
            .foldHeight(22).clipped()
            if let accessory { accessory }
            if let summary { Text(summary).foldFont(12.5).foregroundStyle(.secondary).lineLimit(1) }
            if let alert { Text(alert).foldFont(12.5).foregroundStyle(.red).lineLimit(1) }
        }
        .padding(.leading, lead == .none ? Tokens.Space.s4 : Tokens.Space.none)
    }

    @ViewBuilder private var words: some View {
        if let titleView { titleView } else if let titleText {
            let working = live != nil && live?.waiting == false
            Text(titleText).foldFont(12.5, weight: .semibold)
                .foregroundStyle(status == .failed ? AnyShapeStyle(Color.red) : working ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary)).lineLimit(1)
                .modifier(Shimmer(active: working && reduceMotion == false))
        }
    }

    @ViewBuilder private func timeView(_ time: FoldTime) -> some View {
        switch time {
        case .fixed(let ms):
            Text(formatCallDuration(ms)).foregroundStyle(.tertiary)
        case .live(let read):
            TickingTimeline(every: 1) { context in
                let timer = read(Int((clock ?? context.date).timeIntervalSince1970 * 1000))
                HStack(spacing: Tokens.Space.s6) {
                    #if os(macOS) // the phone has room for one time: the call's, or the turn's while no call goes
                    if let turn = timer.turnMs { Text(formatCallDuration(turn)).foldFont(11.5).foregroundStyle(.quaternary).lineLimit(1) }
                    #endif
                    Text(formatCallDuration(timer.primaryMs)).foldFont(12).foregroundStyle(timer.slow ? AnyShapeStyle(Color(Tokens.Status.slowCall)) : AnyShapeStyle(.tertiary)).lineLimit(1)
                }
                .monospacedDigit().fixedSize()
            }
        }
    }

    // MARK: live

    private var glow: some View {
        let state = live ?? last
        return GlowEdge(color: state.erred ? .red : state.waiting ? Color(Tokens.Attention.approval) : .thought, waiting: state.waiting, moves: reduceMotion == false, cornerRadius: WorkCard.radius)
            .opacity(live != nil ? 1 : 0).allowsHitTesting(false)
    }

    /// The glow is drawn while live and for the moment it takes to fade; a run that ends leaves what `FoldFinish` says, and a tick gives its place back.
    private func finish(was: Bool, now: Bool) {
        if now { glowing = true; return }
        let ended = FoldFinish.lead(wasLive: was, status: status, erred: last.erred)
        finished = ended.shown
        guard was else { return }
        Task {
            try? await Task.sleep(for: .seconds(FoldFinish.glowFade))
            glowing = false
            guard ended.fades else { return }
            try? await Task.sleep(for: .seconds(FoldFinish.tickHold))
            withAnimation(.smooth(duration: 0.3)) { finished = .none }
        }
    }
}

/// The lead of a card's line: 16 pt, whatever it is.
public struct FoldStatusMark: View {
    let status: FoldStatus

    public init(status: FoldStatus) { self.status = status }

    public var body: some View {
        Group {
            switch status {
            case .none: EmptyView()
            case .thinking: Twinkle()
            case .running: SpinningRing(diameter: 11, lineWidth: 1.5, color: .secondaryLabelColor)
            case .waiting: Circle().fill(Color(Tokens.Attention.approval)).frame(width: 8, height: 8).shadow(color: Color(Tokens.Attention.approval).opacity(0.6), radius: 3)
            case .done: FoldDoneMark()
            case .failed: Glyph(.warning, size: 12, bold: true).foregroundStyle(.red)
            case .stopped: Glyph(.stopFilled, size: 8).foregroundStyle(.secondary)
            case .mark(let icon, let tone): Glyph(icon, size: 13).foregroundStyle(tone.color)
            }
        }
        .frame(width: 16, height: 16)
        .accessibilityHidden(true)
    }
}

/// The tick a run leaves when it ends: it bounces once.
private struct FoldDoneMark: View {
    @State private var ticks = 0

    var body: some View {
        Glyph(.checkCircleFilled, size: 12).foregroundStyle(.green)
            .glyphKick(ticks)
            .onAppear { ticks += 1 }
    }
}

extension FoldTone {
    var color: Color {
        switch self {
        case .good: .green
        case .warning: .orange
        case .bad: .red
        case .quiet: .secondary
        }
    }
}
