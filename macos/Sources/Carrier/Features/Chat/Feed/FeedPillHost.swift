import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// The Reply pill over the rows: a view of the list no larger than the pill, so what is around it is still the rows', and that stays with the words it is for while the feed grows above them.
@MainActor final class FeedPillHost {
    private unowned let list: FeedListView
    private var host: NSHostingView<FeedPillView>?
    private var place: FeedPlace?

    init(list: FeedListView) { self.list = list }

    var views: [NSView] { host.map { [$0] } ?? [] }

    func watch() {
        let words = withObservationTracking { ReplyPill.shared.words } onChange: { [weak self] in
            Task { @MainActor in self?.watch() }
        }
        show(words)
    }

    private func show(_ words: SelectedWords?) {
        host?.removeFromSuperview()
        host = nil
        guard let words, let owner = list.hosts.first(where: { $0.value.frame.contains(CGPoint(x: words.at.x, y: words.at.y)) })?.key, let top = list.geometry.top(of: owner) else { return }
        let made = NSHostingView(rootView: FeedPillView(words: words.text, surroundings: list.surroundings))
        made.safeAreaRegions = []
        let y = words.below ? words.at.y + Tokens.Space.s6 : words.at.y - 36
        made.frame = CGRect(origin: CGPoint(x: max(0, words.at.x - Tokens.Space.s6), y: y), size: made.fittingSize)
        list.document.addSubview(made, positioned: .above, relativeTo: nil)
        host = made
        place = FeedPlace(row: owner, distance: top - y)
    }

    func follow() {
        guard let host, let place, let y = list.geometry.offset(for: place) else { return }
        host.setFrameOrigin(CGPoint(x: host.frame.minX, y: y))
        if list.document.subviews.last !== host { list.document.addSubview(host, positioned: .above, relativeTo: nil) }
    }
}

private struct FeedPillView: View {
    let words: String
    let surroundings: FeedSurroundings

    var body: some View {
        SelectionReplyPill(words: words, done: { ReplyPill.shared.hide() })
            .onHover { ReplyPill.shared.overPill = $0 }
            .environment(\.self, surroundings.environment)
    }
}
