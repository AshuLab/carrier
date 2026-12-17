import CarrierCore
import CarrierUI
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
struct PreparationGroupView: View {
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
    /// The rows the person folded, by id: a row with a progress line starts open.
    @State private var folded: Set<String> = []
    /// Whether the person opened the folded group.
    @State private var opened = false

    private var steps: [StepRow] { group.steps }
    /// It is drawn as one that could not be prepared: the host's failed one, or a restore that stopped.
    private var couldNot: Bool { failed || group.stopped }
    private var current: StepRow? { couldNot ? nil : steps.last { $0.status == .running } }
    /// Changes when the step it is on does.
    private var key: String { current?.id ?? "" }

    var body: some View {
        if group.live {
            TickingTimeline(every: 1) { context in
                group(elapsed: context.date.timeIntervalSince(since))
            }
            .onChange(of: key, initial: true) { since = Date() }
            .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: steps)
        } else if group.stopped {
            group(elapsed: 0)
        } else {
            foldedGroup
        }
    }

    /// The group after the agent answered: its one line, and the rows it had under it once opened.
    private var foldedGroup: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.none) {
            Button { opened.toggle() } label: {
                HStack(spacing: Tokens.Space.s8) {
                    Text(Copy.epicsPrepDone()).scaledFont(12.5, weight: .semibold).lineLimit(1).padding(.leading, Tokens.Space.s4)
                    Spacer(minLength: 0)
                    if let ms = group.ms { Text(formatCallDuration(ms)).scaledFont(12, weight: .medium).monospacedDigit().foregroundStyle(.tertiary).lineLimit(1) }
                    LogChevron(open: opened).frame(width: 16)
                }
                .frame(height: 30)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(opened ? Copy.chatToolHintHide() : Copy.chatToolHintShow())
            if opened {
                VStack(alignment: .leading, spacing: Tokens.Space.none) {
                    ForEach(steps) { row in
                        StepRowView(row: row, open: row.openable && folded.contains(row.id) == false, time: nil) {
                            if folded.remove(row.id) == nil { folded.insert(row.id) }
                        }
                    }
                    Color.clear.frame(height: Tokens.Space.s4)
                }
                .transition(reduceMotion ? .opacity : .reveal)
            }
        }
        .padding(.horizontal, Tokens.Space.s10)
        .workCard()
        .animation(reduceMotion ? nil : .smooth(duration: 0.35), value: opened)
        .accessibilityElement(children: .contain)
    }

    private func group(elapsed: TimeInterval) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.none) {
            header
            VStack(alignment: .leading, spacing: Tokens.Space.none) {
                ForEach(steps) { row in
                    StepRowView(row: row, open: row.openable && folded.contains(row.id) == false, time: row.id == current?.id && stepTimerShown(row.status, elapsed: elapsed) ? clock(elapsed) : nil) {
                        if folded.remove(row.id) == nil { folded.insert(row.id) }
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            if let current, stepSlow(current.step, current.status, elapsed: elapsed) {
                VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                    Text(Copy.epicsPrepStillWaiting(clock: clock(elapsed))).fontWeight(.semibold)
                    Text(Copy.epicsPrepSlowDetail())
                }
                .scaledFont(11.5).foregroundStyle(Color.slowCall)
                .padding(.leading, Tokens.Space.s28).padding(.vertical, Tokens.Space.s6)
                .transition(.opacity)
            }
            // the host's reason sits under the failed row; a failure that left no reason says only that it stopped
            if couldNot, steps.contains(where: { $0.reason != nil }) == false {
                Text(Copy.epicsPrepStopped()).scaledFont(11.5).foregroundStyle(.red).padding(.leading, Tokens.Space.s28).padding(.vertical, Tokens.Space.s6)
            }
            if let refusal {
                Text(refusal).scaledFont(11.5).foregroundStyle(.red).textSelection(.enabled)
                    .padding(.leading, Tokens.Space.s28).padding(.vertical, Tokens.Space.s6)
            }
            if failed, group.live {
                Button(Copy.epicsTryAgain(), action: retry).buttonStyle(.carrier(.glass))
                    .padding(.leading, Tokens.Space.s28).padding(.vertical, Tokens.Space.s6)
            }
            Color.clear.frame(height: Tokens.Space.s4)
        }
        .padding(.horizontal, Tokens.Space.s10)
        .workCard()
        .accessibilityElement(children: .contain)
    }

    private var header: some View {
        HStack(spacing: Tokens.Space.s10) {
            if couldNot {
                Glyph(.exclamation, size: 11, bold: true).foregroundStyle(Color.red).frame(width: LogMetrics.node, height: LogMetrics.node)
            } else {
                SpinningRing(diameter: 11, lineWidth: 1.5, color: .secondaryLabelColor).frame(width: LogMetrics.node, height: LogMetrics.node)
            }
            Text(couldNot ? Copy.epicsPrepFailed() : Copy.epicsPrepPreparing()).scaledFont(12.5, weight: .semibold).foregroundStyle(couldNot ? AnyShapeStyle(Color.red) : AnyShapeStyle(.secondary)).lineLimit(1)
            Spacer(minLength: 0)
            if couldNot == false {
                Button(action: cancel) { Text(Copy.epicsCancel()).scaledFont(12).padding(.horizontal, Tokens.Space.s6).padding(.vertical, Tokens.Space.s4).contentShape(Rectangle()) }
                    .buttonStyle(CarrierButtonStyle(.bare)).foregroundStyle(.secondary)
            }
        }
        .frame(height: 30)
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
        VStack(alignment: .leading, spacing: Tokens.Space.none) {
            // a row with nothing to open is plain text for VoiceOver, not a button that does nothing
            if row.openable {
                Button(action: toggle) { line }
                    .buttonStyle(.plain)
                    .accessibilityHint(open ? Copy.chatToolHintHide() : Copy.chatToolHintShow())
            } else {
                line
            }
            if open, let detail = row.progress ?? row.reason {
                detailView(detail).padding(.leading, Tokens.Space.s28).padding(.top, Tokens.Space.s2).padding(.bottom, Tokens.Space.s6)
            }
        }
    }

    private var line: some View {
        HStack(spacing: Tokens.Space.s10) {
            node
            Text(row.line).fontWeight(.medium).foregroundStyle(row.status == .failed ? Color.red : .primary).lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(time ?? "").scaledFont(11).monospacedDigit().foregroundStyle(.tertiary).lineLimit(1).frame(width: LogMetrics.durationColumn, alignment: .trailing)
            LogChevron(open: open).opacity(row.openable ? 1 : 0)
        }
        .scaledFont(12)
        .padding(.trailing, Tokens.Space.s6).frame(height: 26)
        .contentShape(Rectangle())
    }

    /// The step's node on the rail: a ring while it goes, its own icon once it ended, a red cross when it failed.
    private var node: some View {
        ZStack {
            Circle().fill(row.status == .failed ? Color.red.opacity(0.18) : .stepNodeFill)
            if row.status == .running {
                SpinningRing(diameter: 9, lineWidth: 1.3, color: .secondaryLabelColor)
            } else if row.status == .failed {
                Glyph(.close, size: LogMetrics.nodeGlyph, bold: true).foregroundStyle(Color.red)
            } else {
                Glyph(row.icon ?? Self.icon(of: row.step), size: LogMetrics.nodeGlyph, bold: true).foregroundStyle(Color.stepNodeInk)
            }
        }
        .frame(width: LogMetrics.node, height: LogMetrics.node)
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
            Text(detail).scaledFont(11).monospacedDigit().foregroundStyle(row.reason == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(Color.red)).textSelection(.enabled)
        }
        .padding(.trailing, Tokens.Space.s6)
    }
}

/// A clone's thin bar: `QuotaBar`'s capsule and gradient in the theme's accent, 4 pt, without its orange from 90 % (a clone that is almost done is not a quota that is almost out).
private struct CloneProgressBar: View {
    let fraction: Double
    @Environment(\.pieceTheme) private var theme

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Color.primary.opacity(0.12)
                LinearGradient(colors: [theme.accent.opacity(0.8), theme.accent], startPoint: .leading, endPoint: .trailing)
                    .frame(width: geometry.size.width * min(max(fraction, 0), 1))
            }
            .clipShape(Capsule())
        }
        .frame(height: 4).animation(.easeOut(duration: 0.25), value: fraction).accessibilityHidden(true)
    }
}
