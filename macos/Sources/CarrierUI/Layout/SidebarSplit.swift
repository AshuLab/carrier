import CarrierCore
import SwiftUI

/// The main window's two columns: the sidebar at the left, the full height of the window, and the detail beside it, with a draggable divider between them. It is ours and not
/// `NavigationSplitView`, which paints the sidebar with its own glass, leaves a seam at the edge and animates its hiding with its own curve: the sidebar here has no surface
/// (the window's, under both columns, is the one surface) and showing or hiding it is one value, `reveal`, that the layout interpolates. The sidebar is always laid out at its final
/// width and only slid out of the window's left edge, so its rows are not laid out again at each step, and the detail takes the room it leaves.
/// The width is kept inside `SidebarStore.widthRange` and gives way to the detail in a narrow window (`SidebarStore.shownWidth`).
public struct SidebarSplit<Sidebar: View, Detail: View>: View {
    let shown: Bool
    let resized: (Double) -> Void
    let sidebar: Sidebar
    let detail: Detail
    @State private var width: Double
    /// Whether the sidebar is out of the window for good, once its slide has ended: it then takes no focus and VoiceOver does not reach it.
    @State private var settledHidden = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// `width` is what the sidebar opens at; `resized` is told the width it was left at once, when a drag of the divider ends. `sidebar` and `detail` are one view each.
    public init(shown: Bool, width: Double, resized: @escaping (Double) -> Void, @ViewBuilder sidebar: () -> Sidebar, @ViewBuilder detail: () -> Detail) {
        self.shown = shown
        self.resized = resized
        self.sidebar = sidebar()
        self.detail = detail()
        _width = State(initialValue: SidebarStore.clamped(width))
    }

    public var body: some View {
        SidebarSplitLayout(width: width, reveal: shown ? 1 : 0) {
            sidebar
                .disabled(settledHidden)
                .accessibilityElement(children: .contain)
                .accessibilityLabel(Copy.sidebarLandmark())
                .accessibilityHidden(settledHidden)
            detail
            SidebarDivider(width: $width, shown: shown, resized: resized)
        }
        .coordinateSpace(.named(splitSpace))
        .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: shown)
        .task(id: shown) {
            guard shown == false else { return settledHidden = false }
            try? await Task.sleep(for: .milliseconds(300))
            if Task.isCancelled == false { settledHidden = true }
        }
    }
}

/// Places the sidebar, the detail and the divider (in that order). `reveal` is 1 with the sidebar shown and 0 hidden, and the layout animates it: the sidebar's right edge is at
/// `reveal` of its width, the detail starts there, and the divider's hit area is the gap that the detail leaves at its left.
private struct SidebarSplitLayout: Layout {
    var width: Double
    var reveal: Double
    var animatableData: Double {
        get { reveal }
        set { reveal = newValue }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions(by: CGSize(width: 1100, height: 600))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 3 else { return }
        let full = SidebarStore.shownWidth(wanted: width, container: bounds.width)
        let visible = full * reveal
        subviews[0].place(at: CGPoint(x: bounds.minX + visible - full, y: bounds.minY), proposal: ProposedViewSize(width: full, height: bounds.height))
        subviews[1].place(at: CGPoint(x: bounds.minX + visible, y: bounds.minY), proposal: ProposedViewSize(width: bounds.width - visible, height: bounds.height))
        subviews[2].place(at: CGPoint(x: bounds.minX + visible, y: bounds.minY), proposal: ProposedViewSize(width: LayoutMetrics.gap, height: bounds.height))
    }
}

/// The strip at the sidebar's right edge, `LayoutMetrics.gap` wide: with Cards on it is the gap between the sidebar and the card, with Cards off nothing is drawn: the window's one surface runs on across it.
/// It takes the pointer only while the sidebar is shown, and VoiceOver finds it as an adjustable value.
private struct SidebarDivider: View {
    @Binding var width: Double
    let shown: Bool
    let resized: (Double) -> Void
    /// Where the divider is while laid out (the sidebar's width as shown), and the width a drag began at.
    @State private var left = 0.0
    @State private var began: Double?
    private static let step = 20.0

    var body: some View {
        Color.clear
            .contentShape(Rectangle())
            .onGeometryChange(for: Double.self) { $0.frame(in: .named(splitSpace)).minX } action: { left = $0 }
            .pointerStyle(shown ? .columnResize : nil)
            .allowsHitTesting(shown)
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .named(splitSpace))
                    .onChanged { drag in
                        let start = began ?? left
                        began = start
                        width = SidebarStore.clamped(start + drag.translation.width)
                    }
                    .onEnded { _ in
                        began = nil
                        resized(width)
                    }
            )
            .accessibilityElement()
            .accessibilityLabel(Copy.sidebarResize())
            .accessibilityValue(Text(Int(left), format: .number))
            .accessibilityHidden(shown == false)
            .accessibilityAdjustableAction { direction in
                width = SidebarStore.clamped(left + (direction == .increment ? Self.step : -Self.step))
                resized(width)
            }
    }
}

private let splitSpace = "sidebarSplit"
