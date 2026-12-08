import CarrierCore
import CarrierUI
import SwiftUI

/// The window's size, put in the environment (`\.windowSize`, for the sheets and popovers over it) by a modifier of its own. The size is state of this modifier and
/// not of `PanelView`: a resize changes it at every step, and only the views that read `\.windowSize` are drawn again, not `PanelView.body` and the header it builds.
private struct WindowSizeShared: ViewModifier {
    @State private var size = CGSize(width: 1100, height: 700)

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
            .environment(\.windowSize, size)
    }
}

extension View {
    func windowSizeShared() -> some View { modifier(WindowSizeShared()) }
}

/// What the terminal drawer may grow to, from the window's height, which this view reads itself so that the page does not draw again at each step of a resize.
struct DrawerCeiling<Content: View>: View {
    @Environment(\.windowSize) private var window
    @ViewBuilder let content: (CGFloat) -> Content

    var body: some View { content(max(220, window.height * 0.6)) }
}

extension View {
    /// With no cards the panels rest on the window, so their corners that meet the window's are drawn by the content itself: clipped concentric with the window's
    /// own corner (the gap the content stands from the edge is what makes it smaller than the window's), and never under `layout.radius`. A card is its own shape.
    @ViewBuilder func windowCorners(_ layout: LayoutMetrics) -> some View {
        if layout.cards {
            self
        } else {
            clipShape(ConcentricRectangle(corners: .concentric(minimum: .fixed(layout.radius)), isUniform: true))
        }
    }
}
