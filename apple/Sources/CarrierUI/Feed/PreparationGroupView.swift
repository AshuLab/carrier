import CarrierCore
import SwiftUI

/// The preparation of a session as a group of the conversation's log (docs/adr/app/0098): the quiet card of the agent's calls, a line that says "Preparing the session" with
/// Cancel at its right, and a row for each step that has started, never one ahead of it (a spinner while it runs, no tick when it ends). It stands under the person's first
/// message, at the top of a fork's conversation, and a restore's after the message that brought the folder back (`preparationGroupPlace`). A step that has a progress line opens to it
/// (git's percentage with its thin bar for a clone, the last line an action wrote); one that finished has nothing to open and no chevron. The time of the step that runs shows at its right
/// once it has run five seconds, and a notice in amber says so when the agent takes twenty seconds to answer. A step that fails stops the preparation: its row shows the red cross and
/// opens by itself to the reason in red, the header says the session could not be prepared, and Try again sits under the list.
/// When the agent answers the group folds into one line, "Prepared the session" with how long it took, and opens to the same rows; a session prepared before is read the same way.
/// A group the host is not on that never finished (a restore that failed, or that the person cancelled) is not folded as prepared: it is drawn open as the failed one is, without Try again,
/// since reopening the session is what goes on from where it stopped.
public struct PreparationGroupView: View {
    let group: PreparationGroup
    /// The preparation the host is on failed (`preparationFailed`): no more Cancel in the header, Try again under the list.
    let failed: Bool
    /// What the host refused when asked to try again or to cancel, in words.
    let refusal: String?
    let retry: () -> Void
    let cancel: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// When the step it is on began, for its time and for saying it is slow.
    @State private var since = Date()
    /// The clock, moved once a second while the group is live. It is not a `TimelineView`: that one went on drawing the group it was made with after the host ended the preparation, so the card kept saying "Waiting for the agent".
    @State private var now = Date()
    @Environment(Viewing.self) private var viewing: Viewing?
    /// The rows the person folded, by id: a row with a progress line starts open.
    @State private var folded: Set<String> = []
    /// Whether the person opened the folded group.
    @State private var opened = false

    public init(group: PreparationGroup, failed: Bool, refusal: String?, retry: @escaping () -> Void, cancel: @escaping () -> Void) {
        self.group = group
        self.failed = failed
        self.refusal = refusal
        self.retry = retry
        self.cancel = cancel
    }

    private var steps: [StepRow] { group.steps }
    /// It is drawn as one that could not be prepared: the host's failed one, or a restore that stopped.
    private var couldNot: Bool { failed || group.stopped }
    private var current: StepRow? { couldNot ? nil : steps.last { $0.status == .running } }
    /// Changes when the step it is on does.
    private var key: String { current?.id ?? "" }

    public var body: some View {
        // one view for every state, so the card that ends does not start over: it folds where it stood (the clock only ticks while it goes, and while someone can see it)
        card(elapsed: group.live ? max(0, now.timeIntervalSince(since)) : 0)
        .task(id: group.live) {
            while group.live, Task.isCancelled == false {
                try? await Task.sleep(for: .seconds(1))
                if viewing?.animates != false { now = Date() }
            }
        }
        .onChange(of: key, initial: true) { since = Date(); now = since }
        .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: steps)
    }

    /// One card for every state: open and with a Cancel while the preparation goes, open with the reason when it could not be done, and one line that opens to
    /// the same rows once the agent answered.
    private func card(elapsed: TimeInterval) -> some View {
        let goes = group.live || group.stopped
        let title = couldNot ? Copy.epicsPrepFailed() : group.live ? Copy.epicsPrepPreparing() : Copy.epicsPrepDone()
        var card = FoldCard(
            label: title, open: goes || opened, foldable: goes == false, toggle: { opened.toggle() },
            status: couldNot ? .failed : group.live ? .running : .none,
            time: goes ? nil : group.ms.map { .fixed(ms: $0) },
            title: title
        ) {
            VStack(alignment: .leading, spacing: Tokens.Space.none) {
                ForEach(steps) { row in
                    StepRowView(row: row, open: row.openable && folded.contains(row.id) == false, time: group.live && row.id == current?.id && stepTimerShown(row.status, elapsed: elapsed) ? clock(elapsed) : nil) {
                        if folded.remove(row.id) == nil { folded.insert(row.id) }
                    }
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
                }
            }
        }
        if group.live, couldNot == false {
            card = card.foldAction {
                Button(action: cancel) { Text(Copy.epicsCancel()).foldFont(12).padding(.horizontal, Tokens.Space.s6).padding(.vertical, Tokens.Space.s4).contentShape(Rectangle()).fingerTall() }
                    .buttonStyle(CarrierButtonStyle(.bare)).foregroundStyle(.secondary)
            }
        }
        // a footer only when there is something in it: an empty one still leaves its margin under the line
        return hasNotices(elapsed: elapsed) ? card.foldFooter { notices(elapsed: elapsed) } : card
    }

    private func hasNotices(elapsed: TimeInterval) -> Bool {
        let slow = group.live && current.map { stepSlow($0.step, $0.status, elapsed: elapsed) } == true
        let stopped = couldNot && steps.contains(where: { $0.reason != nil }) == false
        return slow || stopped || refusal != nil || (failed && group.live)
    }

    /// Under the rows: the amber notice when the agent is slow, why it stopped, what the host refused, and Try again.
    @ViewBuilder private func notices(elapsed: TimeInterval) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.none) {
            if group.live, let current, stepSlow(current.step, current.status, elapsed: elapsed) {
                VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                    Text(Copy.epicsPrepStillWaiting(clock: clock(elapsed))).fontWeight(.semibold)
                    Text(Copy.epicsPrepSlowDetail())
                }
                .foldFont(11.5).foregroundStyle(Color.slowCall)
                .padding(.leading, Tokens.Space.s28).padding(.vertical, Tokens.Space.s6)
                .transition(.opacity)
            }
            // the host's reason sits under the failed row; a failure that left no reason says only that it stopped
            if couldNot, steps.contains(where: { $0.reason != nil }) == false {
                Text(Copy.epicsPrepStopped()).foldFont(11.5).foregroundStyle(.red).padding(.leading, Tokens.Space.s28).padding(.vertical, Tokens.Space.s6)
            }
            if let refusal {
                Text(refusal).foldFont(11.5).foregroundStyle(.red).textSelection(.enabled)
                    .padding(.leading, Tokens.Space.s28).padding(.vertical, Tokens.Space.s6)
            }
            if failed, group.live {
                Button(Copy.epicsTryAgain(), action: retry).buttonStyle(.carrier(.glass))
                    .padding(.leading, Tokens.Space.s28).padding(.vertical, Tokens.Space.s6)
            }
        }
    }

    private func clock(_ seconds: TimeInterval) -> String {
        let total = Int(seconds)
        return "\(total / 60):" + String(format: "%02d", total % 60)
    }
}

/// One step: its node, the words, the time of the one that runs and the chevron of a row that opens, which opens to the progress line.
private struct StepRowView: View {
    let row: StepRow
    let open: Bool
    let time: String?
    let toggle: () -> Void

    var body: some View {
        // a row with nothing to open is plain text for VoiceOver, not a button that does nothing
        FoldCardRow(.step(row.line), node: node, result: time, failed: row.status == .failed, open: open, toggle: row.openable ? toggle : nil) {
            if let detail = row.progress ?? row.reason { detailView(detail).padding(.top, Tokens.Space.s2) }
        }
    }

    /// The step's node on the rail: a ring while it goes, its own icon once it ended, a red cross when it failed.
    private var node: FoldNode {
        switch row.status {
        case .running: .running
        case .failed: .failed
        default: .icon(row.icon ?? Self.icon(of: row.step))
        }
    }

    private static func icon(of step: String) -> AppIcon {
        switch step {
        case "clone", "fetch": .download
        case "project": .folder
        case "worktree", "checkout", "restore": .gitBranch
        case "agent": .robot
        case "message": .send
        default: .circle
        }
    }

    /// The line a step is at: git's own percentage with its thin bar for a clone, the last line an action wrote, or the reason in red.
    @ViewBuilder private func detailView(_ detail: String) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s5) {
            if row.reason == nil, let fraction = progressFraction(detail) {
                CloneProgressBar(fraction: fraction)
            }
            Text(detail).foldFont(11).monospacedDigit().foregroundStyle(row.reason == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(Color.red)).textSelection(.enabled)
        }
        .padding(.trailing, Tokens.Space.s6)
    }
}

/// A clone's thin bar: `QuotaBar`'s capsule and gradient in the theme's accent, 4 pt, without its orange from 90 % (a clone that is almost done is not a quota that is almost out).
private struct CloneProgressBar: View {
    let fraction: Double
    @Environment(\.pieceTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Color.primary.opacity(0.12)
                LinearGradient(colors: [theme.accent.opacity(0.8), theme.accent], startPoint: .leading, endPoint: .trailing)
                    .frame(width: geometry.size.width * min(max(fraction, 0), 1))
            }
            .clipShape(Capsule())
        }
        .frame(height: 4).animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: fraction).accessibilityHidden(true)
    }
}
