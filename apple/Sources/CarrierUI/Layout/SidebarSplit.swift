import CarrierCore
import SwiftUI

/// The main window's two columns: the sidebar at the left, the full height of the window, and the detail beside it, with a draggable divider between them. It is ours and not
/// `NavigationSplitView`, which paints the sidebar with its own glass, leaves a seam at the edge and animates its hiding with its own curve: `surface` is what the sidebar rests on
/// (clear while the window's one surface is under both columns), as wide as the sidebar shows, and showing or hiding it moves one value, `reveal`, that the layout interpolates. The sidebar stays where it is, always laid out at its final
/// width, so its rows are not laid out again at each step: it fades, shrinks a little and blurs, and the detail grows over it.
/// The width is kept inside `SidebarStore.widthRange` and gives way to the detail in a narrow window (`SidebarStore.shownWidth`).
public struct SidebarSplit<Surface: View, Sidebar: View, Detail: View>: View {
    let shown: Bool
    let resized: (Double) -> Void
    let surface: Surface
    let sidebar: Sidebar
    let detail: Detail
    @State private var width: Double
    /// Whether the sidebar is out of the window for good, once the animation has ended: it then takes no focus and VoiceOver does not reach it.
    @State private var settledHidden = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// `width` is what the sidebar opens at; `resized` is told the width it was left at once, when a drag of the divider ends. `surface`, `sidebar` and `detail` are one view each.
    public init(shown: Bool, width: Double, resized: @escaping (Double) -> Void, @ViewBuilder surface: () -> Surface, @ViewBuilder sidebar: () -> Sidebar, @ViewBuilder detail: () -> Detail) {
        self.shown = shown
        self.resized = resized
        self.surface = surface()
        self.sidebar = sidebar()
        self.detail = detail()
        _width = State(initialValue: SidebarStore.clamped(width))
    }

    public var body: some View {
        SidebarSplitLayout(width: width, reveal: shown ? 1 : 0) {
            surface.allowsHitTesting(false).accessibilityHidden(true)
            sidebar
                // it goes to the back while the detail covers it; coming back it waits for the detail to uncover some of it
                .animation(reduceMotion ? nil : .easeOut(duration: 0.15).delay(shown ? 0.05 : 0)) {
                    $0.opacity(shown ? 1 : 0)
                        .scaleEffect(shown ? 1 : 0.9, anchor: .leading)
                        .blur(radius: shown ? 0 : 16)
                }
                // the detail may have no surface of its own (Cards off), and a click must not reach what is under it
                .allowsHitTesting(shown)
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

/// Places the surface, the sidebar, the detail and the divider (in that order). `reveal` is 1 with the sidebar shown and 0 hidden, and the layout animates it: the sidebar does not move, the surface ends where the detail
/// starts at `reveal` of its width, and the divider's hit area is the gap that the detail leaves at its left.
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
        guard subviews.count == 4 else { return }
        let full = SidebarStore.shownWidth(wanted: width, container: bounds.width)
        let visible = full * reveal
        subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.minY), proposal: ProposedViewSize(width: visible, height: bounds.height))
        subviews[1].place(at: CGPoint(x: bounds.minX, y: bounds.minY), proposal: ProposedViewSize(width: full, height: bounds.height))
        subviews[2].place(at: CGPoint(x: bounds.minX + visible, y: bounds.minY), proposal: ProposedViewSize(width: bounds.width - visible, height: bounds.height))
        subviews[3].place(at: CGPoint(x: bounds.minX + visible, y: bounds.minY), proposal: ProposedViewSize(width: LayoutMetrics.gap, height: bounds.height))
    }
}

/// The strip at the sidebar's right edge, `LayoutMetrics.gap` wide: with Cards on it is the gap between the sidebar and the card, with Cards off nothing is drawn and it lies over the page's own left margin.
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
            #if os(macOS) // macOS only: `pointerStyle` is the Mac's pointer
            .pointerStyle(shown ? .columnResize : nil)
            #endif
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
