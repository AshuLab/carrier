#if !CARRIER_RELEASE
import CarrierCore
import CarrierUI
import SwiftUI

/// The button's page: each variant, then what it carries, its corners, and each state across the variants. Every example is in the four sizes.
struct ComponentButtonVariants: View {
    private typealias Variant = CarrierButtonStyle.Variant
    /// `.bare` draws only a fill under the pointer: there is nothing to look at.
    private let all = Variant.allCases.filter { $0 != .bare }

    var body: some View {
        ComponentSection("1 · variant — small · regular · large · toolbar") {
            ForEach(all, id: \.self) { variant in ComponentSizes(".\(variant)") { words($0, variant) } }
        }
        ComponentSection("2 · content") {
            ComponentSizes("words") { words($0, .secondary) }
            ComponentSizes("icon + words") { size in
                Button {} label: { Label(sample(.action), icon: .plus, size: size.glyph) }.buttonStyle(.carrier(.secondary, size: size))
            }
            ComponentSizes("trailingIcon") { size in
                Button {} label: { Label(sample(.action), icon: .arrowRight, size: size.glyph) }.buttonStyle(.carrier(.secondary, size: size, trailingIcon: true))
            }
            ComponentSizes("iconOnly") { glyph($0, .secondary) }
            // side by side with no capsule and no lines: a preview's header, a row under the pointer
            ComponentSizes(".ghost, iconOnly, side by side") { size in
                HStack(spacing: Tokens.Space.s4) {
                    ForEach([AppIcon.copy, .search, .close], id: \.self) { icon in
                        Button {} label: { Glyph(icon, size: size.iconOnlyGlyph) }.buttonStyle(.carrier(.ghost, size: size, iconOnly: true))
                            .accessibilityLabel(sample(.action))
                    }
                }
                .padding(.trailing, Tokens.Space.s14)
            }
        }
        ComponentSection("3 · corners") {
            ComponentSizes("corners: .rounded") { size in
                Button {} label: { Label(sample(.action), icon: .plus, size: size.glyph) }.buttonStyle(.carrier(.secondary, size: size, corners: .rounded))
            }
            ComponentSizes("corners: .capsule, iconOnly") { glyph($0, .secondary, corners: .capsule) }
        }
        ComponentSection("4 · disabled") {
            ForEach(all, id: \.self) { variant in ComponentSizes(".\(variant)") { words($0, variant).disabled(true) } }
        }
        ComponentSection("5 · role: .destructive") {
            ForEach(all, id: \.self) { variant in
                ComponentSizes(".\(variant)") { size in Button(sample(.cancel), role: .destructive) {}.buttonStyle(.carrier(variant, size: size)) }
            }
        }
        ComponentSection("6 · loading") {
            ForEach(all.filter { $0 != .link }, id: \.self) { variant in ComponentSizes(".\(variant)") { words($0, variant, loading: true) } }
        }
        ComponentSection("7 · selected") {
            ForEach([Variant.secondary, .ghost], id: \.self) { variant in
                ComponentSizes(".\(variant), iconOnly") { size in
                    Button {} label: { Glyph(.folder, size: size.iconOnlyGlyph) }.buttonStyle(.carrier(variant, size: size, iconOnly: true, selected: true))
                        .accessibilityLabel(sample(.action))
                }
            }
        }
    }

    private func words(_ size: CarrierButtonStyle.Size, _ variant: Variant, loading: Bool = false) -> some View {
        Button(sample(.action)) {}.buttonStyle(.carrier(variant, size: size, loading: loading))
    }

    private func glyph(_ size: CarrierButtonStyle.Size, _ variant: Variant, corners: CarrierButtonStyle.Corners? = nil) -> some View {
        Button {} label: { Glyph(.plus, size: size.iconOnlyGlyph) }.buttonStyle(.carrier(variant, size: size, iconOnly: true, corners: corners))
            .accessibilityLabel(sample(.action))
    }
}
#endif
