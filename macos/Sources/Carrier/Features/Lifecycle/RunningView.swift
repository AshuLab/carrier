import CarrierCore
import CarrierUI
import SwiftUI

/// The Carrier home's Running section; a thin mapping of `runningSection(_:)`. Clicking a card selects the epic.
struct RunningView: View {
    private let timeChanges = TimeFormatChanges()
    let snapshot: PanelSnapshot
    @Binding var selection: Selection

    var body: some View {
        let section = runningSection(snapshot)
        VStack(alignment: .leading, spacing: Tokens.Space.s8) {
            OverviewTitle(title: snapshot.isStopping ? Copy.fleetStoppingFinishing() : snapshot.paused ? Copy.fleetPausedFinishing() : Copy.lifecycleRunning(), detail: Copy.lifecycleSlotsInUse(busy: snapshot.slots.busy, total: snapshot.slots.total))
            if section.cards.isEmpty {
                OverviewCard { EmptyStateView(state: .idle).frame(minHeight: 170) }
            } else {
                ForEach(section.cards.indices, id: \.self) { card(section.cards[$0]) }
                freeRoom(section.room)
            }
        }
    }

    /// What is left of the slots, drawn like a row of the cards above but empty: the same fill, with a dashed edge.
    private func freeRoom(_ room: FreeRoom) -> some View {
        HStack(spacing: Tokens.Space.s12) {
            Glyph(room.hasRoom ? .plus : .circleFilled, size: room.hasRoom ? 12 : 5, bold: true)
                .foregroundStyle(.tertiary)
                .frame(width: 28, height: 28)
                .overlay(Circle().strokeBorder(Color.secondary.opacity(0.4), style: StrokeStyle(lineWidth: 1.5, dash: [3, 3])))
            VStack(alignment: .leading, spacing: Tokens.Space.s1) {
                Text(room.title).fontWeight(.semibold)
                Text(room.line).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
        }
        .padding(.horizontal, Tokens.Space.s14).padding(.vertical, Tokens.Space.s12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.panel).fill(Color.secondary.opacity(0.08)))
        .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.panel).strokeBorder(Color.secondary.opacity(0.4), style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
    }

    /// One epic: its line and progress on top, a row for each of its agents under it. The first row opens the epic.
    private func card(_ card: RunningCard) -> some View {
        OverviewCard(fullWidthDividers: true) {
            OverviewLinkRow(action: { selection = card.selection }) {
                StateGlyph(state: .running).frame(width: 28, height: 28)
                VStack(alignment: .leading, spacing: Tokens.Space.s1) {
                    Text(card.title).fontWeight(.semibold)
                    Text(card.progressLine).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                if let progress = card.progress {
                    HStack(spacing: Tokens.Space.s10) {
                        Text(Copy.lifecycleProgressPercent(percent: Int((progress * 100).rounded()))).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        if let steps = card.steps {
                            SegmentedProgress(done: steps.done, total: steps.total).frame(width: 120)
                        } else {
                            ProgressView(value: progress).tint(.green).frame(width: 120)
                        }
                    }
                }
            }
            ForEach(card.agents.indices, id: \.self) { agent(card.agents[$0]) }
        }
    }

    /// A child of the epic's row above it, so no chevron: its avatar lines up under the epic's icon.
    private func agent(_ row: AgentRow) -> some View {
        OverviewLinkRow {
            RunningAvatar(initial: row.initial, running: row.running)
            VStack(alignment: .leading, spacing: Tokens.Space.s1) {
                Text([row.agent, row.role, row.round].compactMap { $0 }.joined(separator: " · ")).fontWeight(.medium)
                Text(row.action).font(.caption.monospaced()).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            Text(row.since).font(.caption.monospaced()).foregroundStyle(.secondary)
        }
    }
}

/// A grey disc with the agent's letter; a white ring turns over it while the session runs, none when it does not.
struct RunningAvatar: View {
    let initial: String
    let running: Bool

    /// The ring over the disc; nil when the session is not running.
    var ring: SpinningRing? { running ? SpinningRing(diameter: 22, lineWidth: 2, color: .white) : nil }

    var body: some View {
        Text(initial).scaledFont(12, weight: .bold).foregroundStyle(.white)
            .frame(width: 28, height: 28)
            .background(Circle().fill(Color.gray))
            .overlay { if let ring { ring.frame(width: 28, height: 28) } }
    }
}
