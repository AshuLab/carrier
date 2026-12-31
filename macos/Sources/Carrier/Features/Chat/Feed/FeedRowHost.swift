import AppKit
import CarrierCore
import SwiftUI

/// What the rows take from the conversation around them: the environment it is drawn in, the feed's width, and how a row is made.
@MainActor @Observable final class FeedSurroundings {
    var environment = EnvironmentValues()
    var width: CGFloat = 0
    @ObservationIgnored var content: (FeedEntry) -> AnyView = { _ in AnyView(EmptyView()) }
}

/// A row in its place: the column's width and margins, as tall as it needs whatever height it is given, and it says that height as soon as it is laid out.
struct FeedHostedRow: View {
    let entry: FeedEntry
    let surroundings: FeedSurroundings
    let measured: (String, CGFloat) -> Void

    var body: some View {
        surroundings.content(entry)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { measured(entry.id, $0) }
            .padding(.horizontal, Tokens.Space.s40)
            .frame(maxWidth: surroundings.width)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .scaledFont(13)
            .environment(\.self, surroundings.environment)
            .environment(\.drawsReplyPill, true)
    }
}

final class FeedRowHost: NSHostingView<FeedHostedRow> {
    required init(rootView: FeedHostedRow) {
        super.init(rootView: rootView)
        sizingOptions = []
        safeAreaRegions = []
    }

    required init?(coder: NSCoder) { nil }

    func show(_ entry: FeedEntry) {
        rootView = FeedHostedRow(entry: entry, surroundings: rootView.surroundings, measured: rootView.measured)
    }
}

/// The feed's content: rows from the top down, read by VoiceOver in the order they stand.
final class FeedDocument: NSView {
    var arrange: () -> Void = {}
    var ordered: () -> [NSView] = { [] }

    override var isFlipped: Bool { true }

    override func layout() {
        super.layout()
        arrange()
    }

    override func accessibilityChildren() -> [Any]? { ordered().flatMap { $0.accessibilityChildren() ?? [] } }
}
