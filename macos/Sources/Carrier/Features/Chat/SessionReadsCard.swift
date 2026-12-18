import CarrierCore
import CarrierUI
import SwiftUI

/// Sessions the agent read one after the other, as one card: the work card and its 30 pt line ("Read", a node for each session, "3 sessions"), folded until the
/// person opens it, over a row for each session that opens it. A single read is `SessionReachRow`.
struct SessionReadsCard: View {
    let reaches: [SessionReach]
    /// The host of the session that read: the sessions it read are that host's.
    let host: String
    let rowId: String
    @Environment(\.feedActions) private var actions
    @State private var local = FeedRowState()
    private var state: FeedRowState { actions.model?.state(ofRow: rowId) ?? local }
    private var catalog: ReferenceCatalog { .of(host) }

    var body: some View {
        let open = state.choice ?? false
        VStack(alignment: .leading, spacing: Tokens.Space.none) {
            Button { flipCard { state.choice = !open } } label: { summary(open: open) }
                .buttonStyle(.plain)
                .accessibilityLabel("\(Copy.chatReachRead()), \(Copy.chatReachSessions(count: reaches.count))")
                .accessibilityValue(open ? Copy.chatReachOpened() : Copy.chatReachFolded())
            if open {
                SettingsDivider().padding(.horizontal, -Tokens.Space.s10)
                VStack(spacing: Tokens.Space.none) {
                    ForEach(Array(reaches.enumerated()), id: \.offset) { _, reach in row(reach) }
                }
                .padding(.horizontal, -Tokens.Space.s6).padding(.vertical, Tokens.Space.s4)
            }
        }
        .padding(.horizontal, Tokens.Space.s10)
        .workCard()
    }

    private func title(_ reach: SessionReach) -> String { reach.sessionId.map { catalog.title(of: $0) ?? Copy.chatReachGone() } ?? Copy.chatReachGone() }

    private var lead: ChatToolGroupView.Lead {
        if reaches.contains(where: { $0.status == .running }) { return .ring }
        if reaches.contains(where: { $0.status == .failed }) { return .failed }
        return reaches.contains { $0.status == .stopped } ? .stopped : .done
    }

    private func summary(open: Bool) -> some View {
        let size = AvatarSize(LogMetrics.node)
        let quiet = AvatarFill.soft(.primary, opacity: 0.14)
        return HStack(spacing: Tokens.Space.s10) {
            LeadView(lead: lead)
            Text(Copy.chatReachRead()).scaledFont(12.5, weight: .semibold)
            AvatarGroup(Array(reaches.enumerated()), id: \.offset, max: 4, size: size, shape: .circle, label: reaches.map(title).joined(separator: ", "), fill: quiet) { _, _ in
                Avatar(size: size, shape: .circle, fill: quiet) { _ in Glyph(.message, size: LogMetrics.nodeGlyph, bold: true).foregroundStyle(Color.stepNodeInk) }
            }
            Text(Copy.chatReachSessions(count: reaches.count)).scaledFont(12.5).foregroundStyle(.secondary).lineLimit(1)
            Spacer(minLength: Tokens.Space.s8)
            CardChevron(open: open, width: 16)
        }
        .scaledFont(12, weight: .medium).monospacedDigit()
        .frame(height: 30)
        .contentShape(Rectangle())
    }

    @ViewBuilder private func row(_ reach: SessionReach) -> some View {
        let id = reach.sessionId
        HoverRow(action: { if let id { actions.open(id) } }) { _ in
            HStack(spacing: Tokens.Space.s10) {
                LeadView(lead: reach.status == .running ? .ring : reach.status == .failed ? .failed : reach.status == .stopped ? .stopped : .done)
                Text(title(reach)).scaledFont(12.5, weight: .semibold).lineLimit(1).truncationMode(.tail)
                if let messages = reach.messages { Text(Copy.chatReachMessages(count: messages)).scaledFont(12.5).foregroundStyle(.secondary).lineLimit(1) }
                Spacer(minLength: Tokens.Space.s8)
                if reach.status == .failed { Text(Copy.chatResultFailed()).foregroundStyle(.orange).fixedSize() }
                if reach.status == .stopped { Text(Copy.chatResultStopped()).foregroundStyle(.secondary).fixedSize() }
                Glyph(.arrowUpRight, size: 10).foregroundStyle(.tertiary).frame(width: 16)
            }
            .scaledFont(12, weight: .medium)
            .padding(.horizontal, Tokens.Space.s6)
            .frame(height: 30)
        }
        .disabled(id == nil)
        .help(Copy.chatReferenceOpen())
        .accessibilityLabel([Copy.chatReachRead() + " " + title(reach), reach.messages.map { Copy.chatReachMessages(count: $0) }].compactMap { $0 }.joined(separator: ", "))
        .accessibilityHint(Copy.chatReferenceOpen())
    }
}
