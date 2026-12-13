#if !CARRIER_RELEASE
import CarrierCore
import CarrierUI
import SwiftUI

/// A component the window lists, by the name of its type.
enum ComponentPage: String, CaseIterable, Identifiable {
    case button = "CarrierButtonStyle"
    case buttonGroup = "CarrierButtonGroup"
    case emptyStateView = "EmptyStateView"

    var id: Self { self }
    var name: String { rawValue }
}

/// The variants of one component, with made-up words, each under the parameters that make it.
struct ComponentVariants: View {
    let page: ComponentPage

    var body: some View {
        FlowLayout(spacing: Tokens.Space.s20) {
            switch page {
            case .button: ComponentButtonVariants()
            case .buttonGroup: ComponentButtonGroupVariants()
            case .emptyStateView:
                emptyStates
                extras
                lines
            }
        }
    }

    @ViewBuilder private var emptyStates: some View {
        ForEach([EmptyStateSize.regular, .compact], id: \.self) { size in
            let name = "size: .\(size)"
            variant(name) { framed(emptyState(size), size) }
            variant(name + ", action") { framed(emptyState(size, action: true), size) }
            variant(name + ", action, other") { framed(emptyState(size, action: true, other: true), size) }
            variant(name + ", .glass, actionIcon") { framed(emptyState(size, action: true, icon: .plus, style: .glass), size) }
            variant(name + ", tint: .orange") { framed(emptyState(size, tint: .orange), size) }
            variant(name + ", tint: .red") { framed(emptyState(size, tint: .red), size) }
            variant(name + ", long line") {
                EmptyStateView(
                    icon: .archive, title: sample(.title), line: [String](repeating: sample(.detail), count: 3).joined(separator: " "),
                    action: (sample(.action), {}), size: size
                ).frame(width: width(size))
            }
            variant(name + ", loading") { EmptyStateView(loading: sample(.title), line: sample(.detail), size: size).frame(width: width(size), height: size == .regular ? 250 : nil) }
        }
    }

    @ViewBuilder private var lines: some View {
        variant("EmptyLine(text)") { EmptyLine(sample(.detail)).frame(width: width(.compact)) }
        variant("EmptyLine(text, loading: true)") { EmptyLine(sample(.title), loading: true).frame(width: width(.compact)) }
    }

    @ViewBuilder private var extras: some View {
        ForEach([EmptyStateSize.regular, .compact], id: \.self) { size in
            let name = "size: .\(size)"
            variant(name + ", .footer") {
                emptyState(size, action: true).footer { Button(sample(.cancel)) {}.buttonStyle(.carrier(.link)) }.frame(width: width(size), height: size == .regular ? 270 : nil)
            }
            variant(name + ", .media") {
                emptyState(size).media { ProviderMark(name: PiecesGalleryData.tools[0], size: size == .regular ? 48 : 32) }.frame(width: width(size), height: size == .regular ? 250 : nil)
            }
            variant(name + ", .untiled") { framed(emptyState(size).untiled(), size) }
            variant(name + ", .outlined") { framed(emptyState(size, action: true).outlined(), size) }
        }
    }

    private func framed(_ view: EmptyStateView, _ size: EmptyStateSize) -> some View {
        view.frame(width: width(size), height: size == .regular ? 250 : nil)
    }

    /// A page's width, and a sidebar's.
    private func width(_ size: EmptyStateSize) -> CGFloat { size == .regular ? 320 : 240 }

    private func emptyState(
        _ size: EmptyStateSize = .regular, action: Bool = false, other: Bool = false, icon: AppIcon? = nil, style: CarrierButtonStyle.Variant = .secondary,
        tint: Color = .secondary
    ) -> EmptyStateView {
        EmptyStateView(
            icon: .archive, title: sample(.title), line: sample(.detail), action: action ? (sample(.action), {}) : nil,
            other: other ? (sample(.cancel), {}) : nil, actionIcon: icon, actionStyle: style, size: size, tint: tint
        )
    }

    /// A variant under the code that makes it, on a faint fill that shows the room it was given.
    private func variant<Content: View>(_ code: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s5) {
            Text(code).scaledFont(11, design: .monospaced).foregroundStyle(.tertiary)
            content().background(RoundedRectangle(cornerRadius: Tokens.Radius.panel).fill(Color.primary.opacity(0.035)))
        }
    }
}
#endif
