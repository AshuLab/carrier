import CarrierCore
import SwiftUI

/// What the agent did in one run, as one glass card (docs/research/macos-app-design/explorations/reasoning-card-states.html): a single line
/// that is always folded until the person opens it, and opens to the steps in the order they were taken, a violet node for each thought and
/// a node for each call, with no line between them. While the agent works the line says what it is doing (thinking, the command that runs, waiting for an
/// answer), with its step, what failed and a timer, and three effects tell it is alive: a shimmer over the words, a glow that runs round
/// the edge (amber while it waits for the person) and a roll when the words change. When the work ends the glow fades, the words roll to
/// the summary and a tick bounces once and gives its place back. With Reduce Motion the effects stop; the icon and the words still tell it.
/// Open or folded is kept in `flipped` by id so a row the lazy feed recycles keeps its state. A session's conversation and the epic's Agent
/// output both draw their runs with it.
public struct ChatToolGroupView: View {
    let id: String
    let group: ToolGroup
    /// Whether the agent is working in this run now (`workInProgress`).
    var live = false
    /// Whether an approval waits for the person.
    var waiting = false
    /// When the turn began, in milliseconds: the timer of a live run counts from it, as the person waited from then.
    var since: Int?
    /// Whether the card is open until the person flips it (the Tool output setting set to expanded); a session's runs start folded.
    var startsOpen = false
    /// The time the timers read instead of the clock; a test sets it.
    var clock: Date?
    @Binding var flipped: Set<String>
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.workingHost) private var host
    #if os(iOS)
    @Environment(\.opensCard) private var opensCard
    #endif

    /// Where the card opens apart from the feed (the phone's sheet): it stays folded and a tap asks for that.
    private var apart: (() -> Void)? {
        #if os(iOS)
        opensCard.map { opens in { opens(id) } }
        #else
        nil
        #endif
    }

    public init(id: String, group: ToolGroup, live: Bool = false, waiting: Bool = false, since: Int? = nil, startsOpen: Bool = false, clock: Date? = nil, flipped: Binding<Set<String>>) {
        self.id = id
        self.group = group
        self.live = live
        self.waiting = waiting
        self.since = since
        self.startsOpen = startsOpen
        self.clock = clock
        _flipped = flipped
    }

    private var steps: [WorkStep] { group.steps }
    /// Whether there is anything to open: steps, and on the phone the subagents too, which the Mac lists in a view of their own.
    private var hasContent: Bool {
        #if os(iOS)
        steps.isEmpty == false || group.subagents.isEmpty == false
        #else
        steps.isEmpty == false
        #endif
    }

    private var open: Bool { apart == nil && startsOpen != flipped.contains(id) && hasContent }

    public var body: some View { card }

    /// Always the one `FoldCard` (the same instance when the run goes live and when it ends), so the finish of a run (the glow that fades, the tick
    /// that bounces and gives its place back) is not lost to a view that changes type.
    private var card: FoldCard<some View> {
        var card = FoldCard(
            label: spoken, open: open, foldable: hasContent, toggle: apart ?? { toggle(id) },
            status: status,
            summary: live ? Copy.chatToolStep(count: max(1, steps.count)) : Copy.chatSummarySteps(count: group.stepCount),
            alert: group.failed > 0 ? Copy.chatToolFailedCount(count: group.failed) : nil,
            time: time, live: live ? FoldLive(waiting: waiting, erred: group.erred) : nil, titleKey: key, clock: clock,
            titleView: { words }, content: { timeline })
        if live == false { card = card.foldAccessory { summaryIcons } }
        // the phone's line has no room for the lines added and removed beside the time and the count of what failed: they are in the steps
        #if os(macOS)
        if live == false, group.added > 0 || group.removed > 0 {
            card = card.foldTrailing {
                HStack(spacing: Tokens.Space.s8) {
                    if group.added > 0 { Text("+\(group.added)").foregroundStyle(.green) }
                    if group.removed > 0 { Text("−\(group.removed)").foregroundStyle(.red) }
                    if let ms = group.durationMs { Text(formatCallDuration(ms)).foregroundStyle(.tertiary) }
                }
            }
        }
        #endif
        return card
    }

    // MARK: the line

    /// What the lead says: what the agent does while it goes, or how the run ended (a run that ends by itself leaves its tick through the card).
    private var status: FoldStatus {
        if live { return group.isWorking ? .running : .thinking }
        return group.erred ? .failed : group.isStopped ? .stopped : .none
    }

    private var time: FoldTime? {
        if live { return .live { now in group.liveTimer(now: now, turnStart: since) } }
        return group.durationMs.map { .fixed(ms: $0) }
    }

    private var spoken: String {
        if live { return liveAccessibility }
        return [group.title(), group.summary(), group.failed > 0 ? Copy.chatToolFailedCount(count: group.failed) : nil].compactMap { $0 }.joined(separator: ", ")
    }

    /// What the line says now; it is also what rolls when it changes.
    private var key: String {
        if live { return "\(group.chip(waiting: waiting)?.label() ?? "")|\(liveLabel)" }
        return "\(group.title()) \(group.summary())"
    }

    /// The words after the chip: none while the chip already says Thinking, which they would only repeat.
    private var showsLabel: Bool { group.chip(waiting: waiting) != .thinking }

    private var liveAccessibility: String {
        let working = Copy.chatGroupWorking()
        if let chip = group.chip(waiting: waiting) { return (showsLabel ? [working, chip.label(), liveLabel] : [working, chip.label()]).joined(separator: ", ") }
        return [working, liveLabel].joined(separator: ", ")
    }

    private var liveLabel: String {
        if waiting { return Copy.chatToolWaitingForAnswer() }
        return group.doing(sessionTitle: { ReferenceCatalog.of(host).title(of: $0) }).map { Copy.chatToolDoingLive(doing: $0) } ?? Copy.chatToolThinking()
    }

    @ViewBuilder private var words: some View {
        if live {
            HStack(spacing: Tokens.Space.s8) {
                if let chip = group.chip(waiting: waiting) { KindChipView(chip: chip) }
                if showsLabel {
                    Text(liveLabel).foldFont(12.5, weight: .semibold).foregroundStyle(.secondary).lineLimit(1)
                        .modifier(Shimmer(active: reduceMotion == false))
                }
            }
        } else {
            Text(group.title()).foldFont(12.5, weight: .semibold).foregroundStyle(group.erred ? Color.red : .primary).lineLimit(1)
        }
    }

    /// One icon for each kind of step, drawn as the node of its rows; under the pointer they spread, and each says its count.
    private var summaryIcons: some View {
        let size = AvatarSize(LogMetrics.node)
        let quiet = AvatarFill.soft(.primary, opacity: 0.14)
        return AvatarGroup(group.summaryParts(), id: \.kind, max: 4, size: size, shape: .circle, label: group.summary(), fill: quiet) { part in
            Avatar(size: size, shape: .circle, fill: part.kind == .thought ? .soft(.thought, opacity: 0.24) : quiet) { _ in
                Glyph(part.kind.icon, size: LogMetrics.nodeGlyph, bold: true).foregroundStyle(part.kind == .thought ? Color.thought : .stepNodeInk)
            }
            .help(part.words)
        }
    }

    // MARK: the steps

    private var timeline: some View {
        let all = steps
        // live, only the last four are drawn so the card does not push the feed while the agent works; the rest is one tap away
        let long = live && all.count > 4
        let asked = flipped.contains("\(id)/earlier")
        let shown = Set((long && asked == false ? Array(all.suffix(4)) : all).map(\.id))
        return VStack(alignment: .leading, spacing: Tokens.Space.none) {
            Unfold(open: long) {
                Button { toggle("\(id)/earlier") } label: {
                    Text(asked == false ? Copy.chatToolEarlierSteps(count: all.count - 4) : Copy.chatToolHideEarlier()).foldFont(11.5).foregroundStyle(.tertiary)
                        .padding(.leading, Tokens.Space.s24).frame(height: 22).contentShape(Rectangle()).fingerTall()
                }
                .buttonStyle(.plain)
            }
            // a step that gives its place to a new one folds as the new one comes in: out of the tree at once, the card would jump
            ForEach(all) { step in
                Unfold(open: shown.contains(step.id)) {
                    switch step {
                    case .thought(let thought): ThoughtRowView(key: "\(id)/\(thought.id)", thought: thought, flipped: $flipped)
                    case .call(let call): CallRowView(key: "\(id)/\(call.id)", call: call, flipped: $flipped)
                    }
                }
                .transition(reduceMotion ? .identity : .reveal)
            }
            #if os(iOS) // the subagents the run launched, with their steps under them (the Mac opens each in a view of its own)
            ForEach(group.subagents) { subagent in SubagentRowView(key: "\(id)/\(subagent.id)", subagent: subagent, flipped: $flipped) }
            #endif
        }
        // a step that comes in pushes the card's edge, so what is under the card goes with it
        .animation(reduceMotion ? nil : .smooth(duration: 0.32), value: all.map(\.id))
    }

    private func toggle(_ key: String) { flip(key, in: $flipped) }
}
