import CarrierCore
import CarrierUI
import SwiftUI

/// Where the feed is, for what stands around it, and how to move it: kept out of the conversation's own state, which a scroll is no reason to draw again.
@MainActor @Observable final class FeedPosition {
    private(set) var visible: Set<String> = []
    private(set) var atEnd = true
    @ObservationIgnored weak var list: FeedListView?

    func go(to target: FeedGlide.Target) { list?.go(to: target) }

    /// The message the person sent is on its way to the end of the feed.
    func sent() {
        list?.sent = CACurrentMediaTime()
        go(to: .end)
    }

    func seen(_ rows: Set<String>, atEnd end: Bool) {
        if visible != rows { visible = rows }
        if atEnd != end { atEnd = end }
    }
}

/// The conversation's rows in `FeedListView`, under the header and over the message box: what covers it is its safe area.
struct FeedList: View {
    let entries: [FeedEntry]
    let model: ConversationModel
    let position: FeedPosition
    let width: CGFloat
    let gap: CGFloat
    /// The room at the end for what floats over it.
    let room: CGFloat
    let followsOutput: Bool
    let placed: () -> Void
    let cancelPreparation: () -> Void

    var body: some View {
        GeometryReader { area in
            FeedListRepresentable(feed: self, insets: area.safeAreaInsets).ignoresSafeArea(.container, edges: .vertical)
        }
    }
}

private struct FeedListRepresentable: NSViewRepresentable {
    let feed: FeedList
    let insets: EdgeInsets

    func makeNSView(context: Context) -> FeedListView {
        let list = FeedListView()
        let (model, position, cancel) = (feed.model, feed.position, feed.cancelPreparation)
        list.surroundings.content = { AnyView(FeedEntryView(entry: $0, model: model, cancelPreparation: cancel)) }
        list.report = FeedReport(
            placed: feed.placed,
            seen: { rows, atEnd in
                // told from inside a pass of layout, where nothing that is drawn may change
                guard rows != position.visible || atEnd != position.atEnd else { return }
                Task { position.seen(rows, atEnd: atEnd) }
            },
            place: { model.place = $0 },
            nearTop: { if model.hasOlder, model.readingOlder == false { Task { await model.loadOlder() } } }
        )
        position.list = list
        list.pill.watch()
        return list
    }

    func updateNSView(_ list: FeedListView, context: Context) {
        list.surroundings.environment = context.environment
        let moved = list.surroundings.width != feed.width || list.geometry.gap != feed.gap
        if list.surroundings.width != feed.width {
            list.surroundings.width = feed.width
            list.geometry.forgetHeights()
        }
        list.geometry.padding = Tokens.Space.s16
        list.geometry.gap = feed.gap
        list.followsOutput = feed.followsOutput
        list.cover(top: insets.top, bottom: insets.bottom)
        list.update(feed.entries, opensAt: feed.model.place, approval: pendingApprovals(feed.model.rows).first?.approvalId)
        list.leave(room: feed.room)
        if moved { list.arrange() }
    }
}

/// The timeline at the edge. It reads the rows on screen here, so a scroll draws it and not the conversation.
struct TimelineOverlay: View {
    let markers: [TurnMarker]
    let position: FeedPosition

    var body: some View {
        ConversationTimeline(markers: markers, current: turns(showing: position.visible, in: markers)) { position.go(to: .top($0)) }
    }
}

/// The way back to the end while the person reads further up, with how many answers came since they left it.
struct FeedEndButton: View {
    let feed: [FeedRow]
    let position: FeedPosition
    @State private var seen: String?
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let items = feed.map { FeedItem(id: $0.id, content: .row($0)) }
        let last = lastSeenRow(in: items)
        let fresh = shown ? newRowCount(in: items, after: seen) : 0
        Group {
            if shown {
                Button { position.go(to: .end) } label: {
                    HStack(spacing: Tokens.Space.s6) {
                        Glyph(.arrowDown, size: 14)
                        if fresh > 0 { Text(Copy.phoneChatNew(count: fresh)).scaledFont(12, weight: .medium) }
                    }
                    .padding(.horizontal, Tokens.Space.s10).frame(height: 30).contentShape(Capsule())
                }
                .buttonStyle(.carrier(.bare, corners: .capsule))
                .glassSurface(flat: Color.primary.opacity(0.07), veil: 0.92, in: Capsule())
                .help(Copy.shortcutLatestMessage()).accessibilityLabel(Copy.shortcutLatestMessage())
                .accessibilityValue(fresh > 0 ? Copy.phoneChatNew(count: fresh) : "")
                .transition(.opacity)
            }
        }
        .padding(.bottom, Tokens.Space.s8)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: shown)
        .onChange(of: last, initial: true) { if position.atEnd { seen = last } }
        // a feed that is passing by its end, or growing faster than it follows, is not one the person left
        .task(id: position.atEnd) {
            if position.atEnd {
                shown = false
                seen = last
            } else {
                try? await Task.sleep(for: .milliseconds(150))
                if Task.isCancelled == false { shown = true }
            }
        }
    }
}

/// The loading line, only for a wait long enough to be noticed.
struct SlowLoadingRow: View {
    @State private var shown = false

    var body: some View {
        LoadingRow().opacity(shown ? 1 : 0)
            .task {
                try? await Task.sleep(for: .milliseconds(400))
                shown = true
            }
    }
}
