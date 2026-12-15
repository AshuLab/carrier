import CarrierCore
import SwiftUI

/// Where the conversation's scroll view is and which feed rows it shows, kept out of the view's own state: the view is drawn again for what
/// it reads, and a scroll or a position set to follow the feed is no reason to lay the whole feed out again.
@MainActor @Observable final class ScrollState {
    var position = ScrollPosition()
    var visible: Set<String> = []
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
    let positioned: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.onChange(of: model.scrolls) {
            // the first load is not eased: it is the end already, seen from the first moment; with Reduce Motion nothing is
            withAnimation(positioned && reduceMotion == false ? .smooth(duration: 0.25) : nil) { scroll.position.scrollTo(edge: .bottom) }
        }
    }
}
