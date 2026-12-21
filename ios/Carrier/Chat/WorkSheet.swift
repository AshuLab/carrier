import CarrierCore
import CarrierUI
import SwiftUI

/// The card a tap opened: the id of its row in the feed.
struct WorkCardRoute: Identifiable {
    let id: String
}

/// What a card of the feed holds, in a sheet over the chat (half height, or the whole of it), so that opening it never moves what the person reads: a run's steps, or what a delegation handed over. A step pushes its whole output and a
/// subagent its own steps, in the sheet. It reads the row from the model, so a run that works fills in while it is looked at.
struct WorkSheet: View {
    let model: ConversationModel
    let row: String
    let host: String
    /// Opens another session: the sheet goes first.
    let opens: (String) -> Void
    @State private var path = NavigationPath()
    @State private var flipped: Set<String> = []
    @State private var detent = PresentationDetent.medium
    @Environment(\.dismiss) private var dismiss
    @AppStorage(Preference.chatShowReasoning) private var showsReasoning

    private struct SubagentPage: Hashable {
        let id: String
    }

    var body: some View {
        NavigationStack(path: $path) {
            root
                .navigationDestination(for: StepRoute.self) { StepDetailScreen(route: $0) }
                .navigationDestination(for: SubagentPage.self) { page in subagent(page.id) }
        }
        .environment(\.opensStep) { path.append(StepRoute(model: model, row: row, call: $0)) }
        .environment(\.opensSubagent) { path.append(SubagentPage(id: $0.id)) }
        .environment(\.feedActions, FeedActions(model: model, opens: { dismiss(); opens($0) }))
        .environment(\.feedRowId, row)
        .environment(\.workingHost, host)
        .environment(\.solidSurfaces, true)
        .environment(Viewing.shared)
        .presentationDetents([.medium, .large], selection: $detent)
        .presentationDragIndicator(.visible)
        // a page pushed in the sheet is read at full height
        .onChange(of: path.count) { _, count in if count > 0 { detent = .large } }
    }

    private var group: ToolGroup? {
        for case .tools(let id, let group) in model.rows.reversed() where id == row { return group.showing(reasoning: showsReasoning) }
        return nil
    }

    private var reach: SessionReach? {
        for case .handedOver(let id, let reach) in model.rows.reversed() where id == row { return reach }
        return nil
    }

    @ViewBuilder private var root: some View {
        if let group {
            let live = group.isWorking || (model.busy && model.rows.last?.id == row)
            page(follows: group.steps.count + group.subagents.count, live: live) {
                WorkStepsList(id: row, group: group, flipped: $flipped)
            }
            .toolbar {
                ToolbarItem(placement: .principal) { heading(group, live: live) }
                ToolbarItem(placement: .topBarTrailing) { closeButton }
            }
        } else if let reach {
            page(follows: 0, live: false) {
                DelegationDetail(reach: reach, host: host).padding(.vertical, Tokens.Space.s12)
            }
            .navigationTitle(reach.kindWords())
            .navigationSubtitle(reach.firstLine)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { closeButton } }
        }
    }

    @ViewBuilder private func subagent(_ id: String) -> some View {
        if let subagent = group?.subagents.first(where: { $0.id == id }) {
            page(follows: subagent.inside.steps.count, live: subagent.status == .running) {
                VStack(alignment: .leading, spacing: Tokens.Space.s8) {
                    WorkStepsList(id: "\(row)/\(id)", group: subagent.inside.showing(reasoning: showsReasoning), flipped: $flipped)
                    if let report = subagent.report {
                        Text(report).scaledFont(14).foregroundStyle(subagent.status == .failed ? AnyShapeStyle(Color.red) : AnyShapeStyle(.secondary))
                            .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, Tokens.Space.s8)
                    }
                }
            }
            .navigationTitle(subagent.title)
            .navigationSubtitle(subagent.type)
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func page(follows count: Int, live: Bool, @ViewBuilder content: () -> some View) -> some View {
        FollowingScroll(count: count, live: live) {
            content()
                .padding(.horizontal, Tokens.Space.s12)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .padding(.horizontal, Tokens.Space.s12).padding(.vertical, Tokens.Space.s8)
        }
        .navigationBarTitleDisplayMode(.inline)
    }

    /// What the card's line says, over the list: the title, and under it the steps, what failed and how long.
    private func heading(_ group: ToolGroup, live: Bool) -> some View {
        VStack(spacing: Tokens.Space.none) {
            Text(live ? Copy.chatGroupWorking() : group.title()).scaledFont(17, weight: .semibold).lineLimit(1)
            TimelineView(.periodic(from: .now, by: 1)) { time in
                let ms = live ? group.liveTimer(now: Int(time.date.timeIntervalSince1970 * 1000)).primaryMs : group.durationMs
                HStack(spacing: Tokens.Space.s6) {
                    Text(Copy.chatSummarySteps(count: max(1, group.stepCount)))
                    if group.failed > 0 { Text(Copy.chatToolFailedCount(count: group.failed)).foregroundStyle(.red) }
                    if let ms { Text(formatCallDuration(ms)) }
                }
                .scaledFont(12).foregroundStyle(.secondary).monospacedDigit().lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var closeButton: some View {
        Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel(Copy.phoneServersClose())
    }
}

/// A scroll that takes a person at its end along as rows come in, while the work goes on; a finished list opens at its start.
private struct FollowingScroll<Content: View>: View {
    let count: Int
    let live: Bool
    @ViewBuilder let content: Content
    @State private var atEnd = true
    @State private var position = ScrollPosition()

    var body: some View {
        ScrollView { content }
            .defaultScrollAnchor(live ? .bottom : .top, for: .initialOffset)
            .scrollPosition($position)
            .onScrollGeometryChange(for: Bool.self) { $0.visibleRect.maxY >= $0.contentSize.height - Tokens.Space.s24 } action: { atEnd = $1 }
            .onChange(of: count) { if live, atEnd { position.scrollTo(edge: .bottom) } }
    }
}
