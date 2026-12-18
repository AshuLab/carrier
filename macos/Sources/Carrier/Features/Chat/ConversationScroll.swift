import CarrierCore
import SwiftUI

/// Where the conversation's scroll view is and which feed rows it shows, kept out of the view's own state: the view is drawn again for what
/// it reads, and a scroll or a position set to follow the feed is no reason to lay the whole feed out again.
@MainActor @Observable final class ScrollState {
    var position = ScrollPosition()
    var visible: Set<String> = []
    /// The glide under way: a new one takes its place, so two do not pull the feed against each other.
    @ObservationIgnored fileprivate var gliding: Task<Void, Never>?
}

/// `scrollPosition` reads the position as it is applied, so applied in the view's own body it would draw the whole feed at each change; here
/// the read is this modifier's.
struct ScrollsWith: ViewModifier {
    let scroll: ScrollState

    func body(content: Content) -> some View {
        @Bindable var scroll = scroll
        content.scrollPosition($scroll.position)
    }
}

/// Takes the feed to the row a clicked quote was taken from, as the model counts a jump.
struct ScrollsToQuote: ViewModifier {
    let model: ConversationModel
    let scroll: ScrollState
    /// The ids of the rows the feed draws, in order.
    let ids: [String]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.onChange(of: model.jumps) {
            guard let row = model.jumpRow else { return }
            scroll.glide(toRow: row, among: ids, reduceMotion: reduceMotion)
        }
    }
}

/// The timeline at the edge. It reads the rows on screen here, so a scroll draws it and not the conversation.
struct TimelineOverlay: View {
    let markers: [TurnMarker]
    let scroll: ScrollState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ConversationTimeline(markers: markers, current: turns(showing: scroll.visible, in: markers)) { id in
            withAnimation(reduceMotion ? nil : .smooth(duration: 0.3)) { scroll.position.scrollTo(id: id, anchor: .top) }
        }
    }
}

/// Takes the feed to its end each time the model counts a scroll (new output while it follows and the person is at the end). The count is read here and not in the
/// conversation's body: it goes up at every update of the message being written, and that must not evaluate the conversation.
struct ScrollsToEnd: ViewModifier {
    let model: ConversationModel
    let scroll: ScrollState
    /// The ids of the rows the feed draws, in order.
    let ids: [String]
    let positioned: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.onChange(of: model.submits) {
            // at the end already, the message comes in where it is; from further up, the feed goes there out of sight
            if model.atEnd {
                withTransaction(Transaction(animation: nil)) { scroll.position.scrollTo(edge: .bottom) }
            } else {
                scroll.glide(toRow: nil, among: ids, reduceMotion: reduceMotion)
            }
        }
        .onChange(of: model.scrolls) {
            // the first load is not eased: it is the end already, seen from the first moment; with Reduce Motion nothing is
            withAnimation(positioned && reduceMotion == false ? .smooth(duration: 0.25) : nil) { scroll.position.scrollTo(edge: .bottom) }
        }
    }
}

extension ScrollState {
    /// Takes the feed to a row (`nil`: the end) with a glide. The lazy stack knows the height of a row only once it is drawn, so an eased scroll over many rows that are not
    /// moves in jumps. From far away the feed first hops (no easing) to a few rows short of the place, where the rows are drawn and measured, and glides the rest; it ends with a
    /// correction that moves nothing when the place was right. Close by it is the glide alone. With Reduce Motion it is the jump.
    @MainActor func glide(toRow row: String?, among ids: [String], reduceMotion: Bool) {
        gliding?.cancel()
        gliding = Task { await glideTask(toRow: row, among: ids, reduceMotion: reduceMotion) }
    }

    @MainActor private func glideTask(toRow row: String?, among ids: [String], reduceMotion: Bool) async {
        let anchor: UnitPoint = row == nil ? .bottom : .center
        func go(_ position: inout ScrollPosition) {
            if let row { position.scrollTo(id: row, anchor: anchor) } else { position.scrollTo(edge: .bottom) }
        }
        let target = row.flatMap { ids.firstIndex(of: $0) } ?? ids.count - 1
        let shown = visible.compactMap { ids.firstIndex(of: $0) }
        guard reduceMotion == false, target >= 0, let low = shown.min(), let high = shown.max() else {
            withTransaction(Transaction(animation: nil)) { go(&position) }
            return
        }
        let near = 3
        // how far the target is from the rows on screen (none: it is on screen)
        let distance = target < low ? low - target : max(0, target - high)
        if distance > 8 {
            let back = target < low
            let hop = back ? min(ids.count - 1, target + near) : max(0, target - near)
            withTransaction(Transaction(animation: nil)) { position.scrollTo(id: ids[hop], anchor: back ? .bottom : .top) }
            try? await Task.sleep(for: .milliseconds(60))
            if Task.isCancelled { return }
        }
        withAnimation(.smooth(duration: 0.45)) { go(&position) }
        try? await Task.sleep(for: .milliseconds(520))
        if Task.isCancelled { return }
        withTransaction(Transaction(animation: nil)) { go(&position) }
    }
}
