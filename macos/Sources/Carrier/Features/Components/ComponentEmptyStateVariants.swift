#if !CARRIER_RELEASE
import CarrierCore
import CarrierUI
import SwiftUI

/// The empty state's page: the regular size on the left and the compact one on the right, in the same case.
struct ComponentEmptyStateVariants: View {
    var body: some View {
        ComponentSection("1 · size — .regular | .compact") {
            pair("") { framed(state($0), $0) }
        }
        ComponentSection("2 · content") {
            pair("long line") { size in
                EmptyStateView(
                    icon: .archive, title: sample(.title), line: [String](repeating: sample(.detail), count: 3).joined(separator: " "),
                    action: (sample(.action), {}), size: size)
            }
            pair(".media") { size in
                framed(state(size).media { ProviderMark(name: "claude", size: size == .regular ? 48 : 32) }, size)
            }
            pair(".untiled") { framed(state($0).untiled(), $0) }
            pair(".outlined") { framed(state($0, action: true).outlined(), $0) }
        }
        ComponentSection("3 · buttons") {
            pair("action") { framed(state($0, action: true), $0) }
            pair("action, other") { framed(state($0, action: true, other: true), $0) }
            pair(".glass, actionIcon") { framed(state($0, action: true, icon: .plus, style: .glass), $0) }
            pair(".footer") { size in
                framed(state(size, action: true).footer { Button(sample(.cancel)) {}.buttonStyle(.carrier(.link)) }, size, height: 270)
            }
        }
        ComponentSection("4 · tint") {
            pair("tint: .orange") { framed(state($0, tint: .orange), $0) }
            pair("tint: .red") { framed(state($0, tint: .red), $0) }
        }
        ComponentSection("5 · loading") {
            pair("loading") { framed(EmptyStateView(loading: sample(.title), line: sample(.detail), size: $0), $0) }
        }
        ComponentSection("6 · EmptyLine — a list inside something else") {
            ComponentSample("EmptyLine(text)", width: width(.compact)) { EmptyLine(sample(.detail)) }
            ComponentSample("EmptyLine(text, loading: true)", width: width(.compact)) { EmptyLine(sample(.title), loading: true) }
        }
    }

    /// The same case in both sizes, one beside the other.
    @ViewBuilder private func pair<Content: View>(_ code: String, @ViewBuilder _ content: (EmptyStateSize) -> Content) -> some View {
        ComponentSample(code.isEmpty ? ".regular" : "\(code), .regular", width: width(.regular)) { content(.regular) }
        ComponentSample(code.isEmpty ? ".compact" : "\(code), .compact", width: width(.compact)) { content(.compact) }
    }

    /// A regular one is centred in a page or a panel; a compact one is as tall as what it holds.
    private func framed(_ view: some View, _ size: EmptyStateSize, height: CGFloat = 250) -> some View {
        view.frame(width: width(size), height: size == .regular ? height : nil)
    }

    /// A page's width, and a sidebar's.
    private func width(_ size: EmptyStateSize) -> CGFloat { size == .regular ? 320 : 240 }

    private func state(
        _ size: EmptyStateSize, action: Bool = false, other: Bool = false, icon: AppIcon? = nil, style: CarrierButtonStyle.Variant = .secondary,
        tint: Color = .secondary
    ) -> EmptyStateView {
        EmptyStateView(
            icon: .archive, title: sample(.title), line: sample(.detail), action: action ? (sample(.action), {}) : nil,
            other: other ? (sample(.cancel), {}) : nil, actionIcon: icon, actionStyle: style, size: size, tint: tint
        )
    }
}
#endif
