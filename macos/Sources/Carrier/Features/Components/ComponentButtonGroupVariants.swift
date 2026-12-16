#if !CARRIER_RELEASE
import CarrierCore
import CarrierUI
import SwiftUI

/// The button group's page: each surface, then what a group holds and its corners. Every example is in the four sizes.
struct ComponentButtonGroupVariants: View {
    var body: some View {
        ComponentSection("1 · surface — small · regular · large · toolbar") {
            ForEach(CarrierButtonGroupSurface.allCases, id: \.self) { surface in
                ComponentSizes(".\(surface)") { size in selected(size, surface: surface) }
            }
        }
        ComponentSection("2 · content") {
            ComponentSizes("icons") { size in
                CarrierButtonGroup(size: size) {
                    icon(.chevronLeft, size)
                    icon(.chevronRight, size)
                }
            }
            ComponentSizes("icons, one disabled") { size in
                CarrierButtonGroup(size: size) {
                    icon(.chevronLeft, size)
                    icon(.chevronRight, size).disabled(true)
                }
            }
            ComponentSizes("icons, one selected") { selected($0) }
            ComponentSizes("icon + counts") { size in
                CarrierButtonGroup(size: size) {
                    Button {} label: { Label("0", icon: .robot, size: size.glyph) }
                    Button {} label: { Label("1", icon: .terminal, size: size.glyph) }
                }
            }
            ComponentSizes("split: words, menu") { size in
                CarrierButtonGroup(size: size) {
                    Button(sample(.action)) {}
                    icon(.chevronDown, size)
                }
            }
        }
        ComponentSection("3 · corners") {
            ComponentSizes("corners: .capsule") { selected($0) }
            ComponentSizes("corners: .rounded") { selected($0, corners: .rounded) }
        }
    }

    private func selected(_ size: CarrierButtonStyle.Size, surface: CarrierButtonGroupSurface = .glass, corners: CarrierButtonStyle.Corners = .capsule) -> some View {
        CarrierButtonGroup(size: size, surface: surface, corners: corners) {
            icon(.squareTerminal, size)
            icon(.folder, size).buttonStyle(.carrier(.ghost, size: size, selected: true))
        }
    }

    private func icon(_ icon: AppIcon, _ size: CarrierButtonStyle.Size) -> some View {
        Button {} label: { Glyph(icon, size: size.iconOnlyGlyph) }.accessibilityLabel(sample(.action))
    }
}
#endif
