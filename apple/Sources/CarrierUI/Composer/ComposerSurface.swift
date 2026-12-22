import CarrierCore
import SwiftUI

private struct ComposerSurface<Edge: View>: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    let padding: EdgeInsets
    let edge: Edge

    #if os(macOS)
    private var radius: CGFloat { Tokens.Radius.panel }
    private var flat: Color { scheme == .dark ? Color.black.opacity(0.22) : Color.primary.opacity(0.07) }
    #else
    private var radius: CGFloat { 26 }
    private var flat: Color { Color.themeCard }
    #endif

    func body(content: Content) -> some View {
        content.padding(padding).background { edge }.glassSurface(flat: flat, in: RoundedRectangle(cornerRadius: radius))
    }
}

extension View {
    public func composerSurface<Edge: View>(
        padding: EdgeInsets = EdgeInsets(top: Tokens.Space.s14, leading: Tokens.Space.s16, bottom: Tokens.Space.s12, trailing: Tokens.Space.s16),
        @ViewBuilder edge: () -> Edge = { EmptyView() }
    ) -> some View {
        modifier(ComposerSurface(padding: padding, edge: edge()))
    }
}
