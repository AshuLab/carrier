#if os(iOS) // iOS only: the Mac opens a subagent in a view of its own; the phone has no room for one, so a run opens to it as a row with its steps under it
import CarrierCore
import SwiftUI

/// A subagent the run launched, as a row of its timeline: its type and what it was asked, how many steps it took or how it ended, and under it, opened, the thoughts and calls it made (the same rows as the run's own) and what it reported back.
struct SubagentRowView: View {
    let key: String
    let subagent: Subagent
    @Binding var flipped: Set<String>
    @Environment(\.opensSubagent) private var opensSubagent

    private var result: String {
        switch subagent.status {
        case .failed: Copy.chatFailed()
        case .stopped: Copy.chatSubagentStopped()
        case .running, .completed: Copy.chatSubagentSteps(count: subagent.steps)
        }
    }

    private var hasDetail: Bool { subagent.inside.steps.isEmpty == false || subagent.report != nil }

    var body: some View {
        FoldCardRow(
            .call(label: subagent.type, subject: subagent.name), node: subagent.status == .running ? .running : .icon(StepKind.subagent.icon), result: result,
            failed: subagent.status == .failed, spoken: subagent.spoken(), open: opensSubagent == nil && flipped.contains(key),
            toggle: hasDetail ? { if let opensSubagent { opensSubagent(subagent) } else { flip(key, in: $flipped) } } : nil
        ) { detail }
    }

    private var detail: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.none) {
            ForEach(subagent.inside.steps) { step in
                switch step {
                case .thought(let thought): ThoughtRowView(key: "\(key)/\(thought.id)", thought: thought, flipped: $flipped)
                case .call(let call): CallRowView(key: "\(key)/\(call.id)", call: call, flipped: $flipped)
                }
            }
            if let report = subagent.report {
                Text(report).foldFont(12.5).foregroundStyle(subagent.status == .failed ? AnyShapeStyle(Color.red) : AnyShapeStyle(.secondary)).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, Tokens.Space.s6)
            }
        }
    }
}
#endif
