import AppKit
import SwiftUI

/// Options of the SwiftUI list: what the epic's open question is made of.
struct SwiftUIOptions {
    /// `LazyVStack` (true) or a plain `VStack` (false, only sensible with a window).
    var lazy = true
    /// `defaultScrollAnchor(.bottom)`.
    var anchorBottom = true
    /// Each row gets `.frame(height:)` from heights remembered by row and width (taken from a measuring pass, as if kept from an earlier opening).
    var remember = false
    /// What keeps the view in place when older rows are put in front: none, the app's `scrollTo(id:anchor:.top)` after the change, or `scrollPosition(id:anchor:)`.
    var comp = "none"
    /// A scroll to the end after the first layout, as the app does three times today.
    var scrollsToEnd = 0
    /// Open with `scrollPosition(id:anchor: .bottom)` on the last row instead of the default anchor.
    var startsOnLast = false
}

@MainActor @Observable final class ListModel {
    var rows: [Row] = []
    var shown = false
    var position = ScrollPosition()
    var anchorId: Int?
    @ObservationIgnored var watch: Int?
    @ObservationIgnored var known: [Int: CGFloat] = [:]
    @ObservationIgnored var tracking = false
    @ObservationIgnored var positions: [Int: CGFloat] = [:]
    @ObservationIgnored var visible: Set<Int> = []
    @ObservationIgnored var realized = 0
    @ObservationIgnored var ids: [Int] = []
    @ObservationIgnored var lastId = -1
    @ObservationIgnored var lastRealized = false
    @ObservationIgnored var options = SwiftUIOptions()

    func appeared(_ id: Int) {
        realized += 1
        ids.append(id)
        if id == lastId { lastRealized = true }
    }
}

struct SwiftUIRoot: View {
    let model: ListModel
    var body: some View {
        if model.shown { SwiftUIList(model: model) } else { Color.clear }
    }
}

struct SwiftUIList: View {
    @Bindable var model: ListModel

    var body: some View {
        ScrollView {
            if model.options.lazy {
                LazyVStack(alignment: .leading, spacing: 0) { rows }.scrollTargetLayout().padding(.vertical, 16)
            } else {
                VStack(alignment: .leading, spacing: 0) { rows }.scrollTargetLayout().padding(.vertical, 16)
            }
        }
        .coordinateSpace(.named("list"))
        .defaultScrollAnchor(model.options.anchorBottom ? .bottom : nil)
        .modifier(Compensation(model: model))
        .onScrollTargetVisibilityChange(idType: Int.self, threshold: 0.5) { ids in model.visible = Set(ids) }
    }

    @ViewBuilder private var rows: some View {
        ForEach(model.rows) { row in
            Column { RowView(row: row) }
                .frame(height: model.options.remember ? model.known[row.id] : nil)
                .onAppear { model.appeared(row.id) }
                .modifier(Tracked(model: model, id: row.id))
        }
    }
}

struct Tracked: ViewModifier {
    let model: ListModel
    let id: Int
    func body(content: Content) -> some View {
        if model.tracking {
            content.onGeometryChange(for: CGFloat.self, of: { $0.frame(in: .named("list")).minY }, action: { model.positions[id] = $0 })
        } else {
            content
        }
    }
}

struct Compensation: ViewModifier {
    @Bindable var model: ListModel
    func body(content: Content) -> some View {
        if model.options.comp == "id" {
            content.scrollPosition(id: $model.anchorId, anchor: model.options.startsOnLast ? .bottom : .top)
        } else {
            content.scrollPosition($model.position)
        }
    }
}

@MainActor final class SwiftUIListController {
    let model = ListModel()
    let host: NSHostingView<SwiftUIRoot>
    init() { host = NSHostingView(rootView: SwiftUIRoot(model: model)) }
    var scroll: NSScrollView? { findScrollView(host) }

    func show(_ rows: [Row]) {
        model.rows = rows
        model.lastId = rows.last?.id ?? -1
        if model.options.startsOnLast { model.anchorId = rows.last?.id }
        model.shown = true
    }

    func prepend(_ older: [Row], anchor: Int?) {
        model.rows.insert(contentsOf: older, at: 0)
        if model.options.comp == "app", let anchor {
            // the app's `readOlder`: after the change, scroll to the row it was on
            Task { @MainActor in
                var t = Transaction(animation: nil); t.disablesAnimations = true
                withTransaction(t) { model.position.scrollTo(id: anchor, anchor: .top) }
            }
        }
    }

    func anchorCandidate() -> Int? { model.visible.sorted().first }
    func anchorY() -> CGFloat? { model.positions[model.watch ?? -1] }
}
