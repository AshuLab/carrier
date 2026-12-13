#if !CARRIER_RELEASE
import CarrierCore
import CarrierUI
import SwiftUI

/// The button's page: each variant in its three sizes, in each state it can be in.
struct ComponentButtonVariants: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s22) {
            ForEach(CarrierButtonStyle.Variant.allCases.filter { $0 != .bare }, id: \.self) { variant in
                VStack(alignment: .leading, spacing: Tokens.Space.s8) {
                    Text(".\(variant)").scaledFont(13, weight: .semibold, design: .monospaced)
                    FlowLayout(spacing: Tokens.Space.s20) {
                        row("small · regular · large · toolbar") { words($0, variant) }
                        row("icon + words") { size in
                            Button {} label: { Label(sample(.action), icon: .plus, size: size.glyph) }.buttonStyle(.carrier(variant, size: size))
                        }
                        row("trailingIcon") { size in
                            Button {} label: { Label(sample(.action), icon: .arrowRight, size: size.glyph) }.buttonStyle(.carrier(variant, size: size, trailingIcon: true))
                        }
                        if variant != .link {
                            row("iconOnly") { size in
                                Button {} label: { Glyph(.plus, size: size.iconOnlyGlyph) }.buttonStyle(.carrier(variant, size: size, iconOnly: true)).accessibilityLabel(sample(.action))
                            }
                            if variant == .ghost {
                                // side by side with no capsule and no lines: a preview's header, a row under the pointer
                                row("iconOnly, side by side") { size in
                                    HStack(spacing: Tokens.Space.s4) {
                                        ForEach([AppIcon.copy, .search, .close], id: \.self) { icon in
                                            Button {} label: { Glyph(icon, size: size.iconOnlyGlyph) }.buttonStyle(.carrier(variant, size: size, iconOnly: true))
                                                .accessibilityLabel(sample(.action))
                                        }
                                    }
                                    .padding(.trailing, Tokens.Space.s14)
                                }
                            }
                            row("loading") { words($0, variant, loading: true) }
                        }
                        if variant == .secondary || variant == .ghost {
                            row("selected") { size in
                                Button {} label: { Glyph(.folder, size: size.iconOnlyGlyph) }.buttonStyle(.carrier(variant, size: size, iconOnly: true, selected: true))
                                    .accessibilityLabel(sample(.action))
                            }
                        }
                        row("role: .destructive") { size in
                            Button(sample(.cancel), role: .destructive) {}.buttonStyle(.carrier(variant, size: size))
                        }
                        row("disabled") { words($0, variant).disabled(true) }
                        if variant != .link {
                            row("corners: .rounded") { size in
                                Button {} label: { Label(sample(.action), icon: .plus, size: size.glyph) }.buttonStyle(.carrier(variant, size: size, corners: .rounded))
                            }
                            row("corners: .capsule, iconOnly") { size in
                                Button {} label: { Glyph(.plus, size: size.iconOnlyGlyph) }.buttonStyle(.carrier(variant, size: size, iconOnly: true, corners: .capsule))
                                    .accessibilityLabel(sample(.action))
                            }
                        }
                    }
                }
            }
        }
    }

    private func words(_ size: CarrierButtonStyle.Size, _ variant: CarrierButtonStyle.Variant, loading: Bool = false) -> some View {
        Button(sample(.action)) {}.buttonStyle(.carrier(variant, size: size, loading: loading))
    }

    private func row<Content: View>(_ code: String, @ViewBuilder _ content: @escaping (CarrierButtonStyle.Size) -> Content) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s5) {
            Text(code).scaledFont(11, design: .monospaced).foregroundStyle(.tertiary)
            HStack(spacing: Tokens.Space.s10) { ForEach(CarrierButtonStyle.Size.allCases, id: \.self) { content($0) } }
                .padding(Tokens.Space.s10)
                .background(RoundedRectangle(cornerRadius: Tokens.Radius.panel).fill(Color.primary.opacity(0.035)))
        }
    }
}
#endif
