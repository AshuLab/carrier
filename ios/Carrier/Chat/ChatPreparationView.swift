import CarrierCore
import CarrierUI
import SwiftUI

/// The preparation of a session as a card of the chat (the Mac's `PreparationGroupView`): while it runs, a line that says so with Cancel and a row for each step that has started; when a step fails, the card says so in red, the failed step opens
/// by itself to the reason in red, and Try again and Cancel sit under the list. A group the host is not on folds into one line, "Prepared the session", that opens to the same rows.
/// Cancel is the caller's: it deletes the session and gives the first message back to the draft.
struct ChatPreparationView: View {
    let group: PreparationGroup
    /// The preparation the host is on failed (`preparationFailed`): the title says so and Try again and Cancel stand under the steps.
    let failed: Bool
    /// What the host refused when asked to try again or to cancel, in words.
    let refusal: String?
    let retry: () -> Void
    let cancel: () -> Void
    @State private var opened = false
    @State private var asking = false

    /// Drawn as one that could not be prepared: the host's failed one, or a restore that stopped.
    private var couldNot: Bool { failed || group.stopped }

    var body: some View {
        if group.live || group.stopped {
            card
        } else {
            folded
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s2) {
            HStack(spacing: Tokens.Space.s10) {
                if couldNot {
                    Glyph(.exclamation, size: 12, bold: true).foregroundStyle(.red).frame(width: LogMetrics.node, height: LogMetrics.node)
                } else {
                    SpinningRing(diameter: 11, lineWidth: 1.5, color: .secondaryLabel).frame(width: LogMetrics.node, height: LogMetrics.node)
                }
                Text(couldNot ? Copy.epicsPrepFailed() : Copy.epicsPrepPreparing()).scaledFont(14, weight: .semibold).foregroundStyle(couldNot ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
                Spacer(minLength: 0)
                if couldNot == false { Button(Copy.epicsCancel(), action: cancel).scaledFont(14).buttonStyle(.borderless).foregroundStyle(.secondary).frame(minHeight: 44) }
            }
            .accessibilityElement(children: .combine)
            ForEach(group.steps) { row in StepLine(row: row) }
            // a failure that left no reason says only that it stopped
            if couldNot, group.steps.contains(where: { $0.reason != nil }) == false {
                Text(Copy.epicsPrepStopped()).scaledFont(13).foregroundStyle(.red).padding(.leading, LogMetrics.node + Tokens.Space.s10)
            }
            if let refusal {
                Text(refusal).scaledFont(13).foregroundStyle(.red).padding(.leading, LogMetrics.node + Tokens.Space.s10).padding(.vertical, Tokens.Space.s4)
            }
            if failed, group.live {
                HStack(spacing: Tokens.Space.s8) {
                    Button(action: retry) { Label(Copy.epicsTryAgain(), systemImage: "arrow.counterclockwise") }.buttonStyle(.glassProminent)
                    Button(Copy.epicsCancel(), action: cancel).buttonStyle(.glass)
                }
                .buttonBorderShape(.capsule).controlSize(.regular).padding(.top, Tokens.Space.s6).padding(.leading, LogMetrics.node + Tokens.Space.s10)
            }
        }
        .padding(.horizontal, Tokens.Space.s12).padding(.vertical, Tokens.Space.s8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous).fill(Color(.secondarySystemBackground)))
        .overlay { if couldNot { RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous).strokeBorder(Color.red.opacity(0.45), lineWidth: 1) } }
        .accessibilityElement(children: .contain)
    }

    /// After the agent answered: one line with how long it took, which opens to the steps.
    private var folded: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s2) {
            Button { withAnimation(.smooth(duration: 0.25)) { opened.toggle() } } label: {
                HStack(spacing: Tokens.Space.s8) {
                    Text(Copy.epicsPrepDone()).scaledFont(14, weight: .semibold)
                    Spacer(minLength: 0)
                    if let ms = group.ms { Text(formatCallDuration(ms)).scaledFont(13).monospacedDigit().foregroundStyle(.tertiary) }
                    Glyph(opened ? .chevronDown : .chevronRight, size: 11).foregroundStyle(.tertiary)
                }
                .frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if opened { ForEach(group.steps) { row in StepLine(row: row) } }
        }
        .padding(.horizontal, Tokens.Space.s12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous).fill(Color(.secondarySystemBackground)))
    }
}

/// One step: its node, the words, and under it the line it is at (git's percentage with its bar for a clone, the last line an action wrote) or the reason in red, which a failed step shows open.
private struct StepLine: View {
    let row: StepRow

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s2) {
            HStack(spacing: Tokens.Space.s10) {
                node
                Text(row.line).scaledFont(14, weight: .medium).foregroundStyle(row.status == .failed ? AnyShapeStyle(.red) : AnyShapeStyle(.primary)).lineLimit(2)
                Spacer(minLength: 0)
            }
            .frame(minHeight: 30)
            if let detail = row.progress ?? row.reason {
                VStack(alignment: .leading, spacing: Tokens.Space.s5) {
                    if row.reason == nil, let fraction = progressFraction(detail) { ProgressView(value: fraction).progressViewStyle(.linear) }
                    Text(detail).scaledFont(13).monospacedDigit().foregroundStyle(row.reason == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(.red)).textSelection(.enabled)
                }
                .padding(.leading, LogMetrics.node + Tokens.Space.s10).padding(.bottom, Tokens.Space.s4)
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// The node on the rail: a ring while it goes, its own icon once it ended, a red cross when it failed.
    private var node: some View {
        ZStack {
            Circle().fill(row.status == .failed ? Color.red.opacity(0.18) : Color.primary.opacity(0.1))
            switch row.status {
            case .running: SpinningRing(diameter: 9, lineWidth: 1.3, color: .secondaryLabel)
            case .failed: Glyph(.close, size: LogMetrics.nodeGlyph, bold: true).foregroundStyle(.red)
            case .done: Glyph(row.icon ?? Self.icon(of: row.step), size: LogMetrics.nodeGlyph, bold: true).foregroundStyle(.secondary)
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
}
