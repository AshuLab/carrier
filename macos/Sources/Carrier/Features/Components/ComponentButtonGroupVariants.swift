#if !CARRIER_RELEASE
import CarrierCore
import CarrierUI
import SwiftUI

/// The button group's page: what the app groups in its header, on each surface and in each size.
struct ComponentButtonGroupVariants: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s22) {
            ForEach(CarrierButtonGroupSurface.allCases, id: \.self) { surface in
                VStack(alignment: .leading, spacing: Tokens.Space.s8) {
                    let name = "surface: .\(surface)"
                    Text(name).scaledFont(13, weight: .semibold, design: .monospaced)
                    FlowLayout(spacing: Tokens.Space.s20) {
                        row("icons, one disabled") { size in
                            CarrierButtonGroup(size: size, surface: surface) {
                                icon(.chevronLeft, size)
                                icon(.chevronRight, size).disabled(true)
                            }
                        }
                        row("icons, one selected") { size in
                            CarrierButtonGroup(size: size, surface: surface) {
                                icon(.squareTerminal, size)
                                icon(.folder, size).buttonStyle(.carrier(.ghost, size: size, selected: true))
                            }
                        }
                        row("icon + counts") { size in
                            CarrierButtonGroup(size: size, surface: surface) {
                                Button {} label: { Label("0", icon: .robot, size: size.glyph) }
                                Button {} label: { Label("1", icon: .terminal, size: size.glyph) }
                            }
                        }
                        row("corners: .rounded") { size in
                            CarrierButtonGroup(size: size, surface: surface, corners: .rounded) {
                                icon(.squareTerminal, size)
                                icon(.folder, size).buttonStyle(.carrier(.ghost, size: size, selected: true))
                            }
                        }
                        row("split: words, menu") { size in
                            CarrierButtonGroup(size: size, surface: surface) {
                                Button(sample(.action)) {}
                                icon(.chevronDown, size)
                            }
                        }
                    }
                }
            }
        }
    }

    private func icon(_ icon: AppIcon, _ size: CarrierButtonStyle.Size) -> some View {
        Button {} label: { Glyph(icon, size: size.iconOnlyGlyph) }.accessibilityLabel(sample(.action))
    }

    /// One example in every size, side by side, under its name.
    private func row<Content: View>(_ code: String, @ViewBuilder _ content: @escaping (CarrierButtonStyle.Size) -> Content) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s5) {
            let name = code + " — small · regular · large · toolbar"
            Text(name).scaledFont(11, design: .monospaced).foregroundStyle(.tertiary)
            HStack(spacing: Tokens.Space.s10) { ForEach(CarrierButtonStyle.Size.allCases, id: \.self) { content($0) } }
                .padding(Tokens.Space.s10)
                .background(RoundedRectangle(cornerRadius: Tokens.Radius.panel).fill(Color.primary.opacity(0.035)))
        }
    }
}
#endif
