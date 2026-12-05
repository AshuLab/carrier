import CarrierCore
import SwiftUI

/// The chip that names where something acts (a host) and opens the menu of hosts: the host's icon, its name and a small up and down pair of chevrons, on a capsule of the text colour at 10 %.
/// The icon is an image the caller makes (as the Remote Hosts sheet makes its host icons) and the words are the caller's. `isOpen` keeps the stronger fill while the menu it opened is open;
/// the menu is `HostMenu`, put under the chip by `.hostMenu(isPresented:...)`.
public struct HostChip: View {
    let icon: Image
    let name: String
    let isOpen: Bool
    let action: () -> Void

    public init(icon: Image, name: String, isOpen: Bool = false, action: @escaping () -> Void) {
        (self.icon, self.name, self.isOpen, self.action) = (icon, name, isOpen, action)
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: Tokens.Space.s6) {
                icon.foregroundStyle(.primary).frame(width: 14, height: 14)
                Text(name).scaledFont(12).lineLimit(1)
                Image(systemName: "chevron.up.chevron.down").scaledFont(9, weight: .semibold).foregroundStyle(.secondary).accessibilityHidden(true)
            }
        }
        .buttonStyle(HostChipStyle(isOpen: isOpen))
        .accessibilityLabel(name)
    }
}

/// The capsule of `HostChip`: a faint fill that is a little stronger under the pointer, while pressed and while its menu is open; dimmed when disabled.
private struct HostChipStyle: ButtonStyle {
    let isOpen: Bool

    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration, isOpen: isOpen) }

    private struct Face: View {
        let configuration: ButtonStyleConfiguration
        let isOpen: Bool
        @Environment(\.isEnabled) private var enabled
        @State private var hovered = false

        var body: some View {
            configuration.label
                .padding(.leading, Tokens.Space.s6).padding(.trailing, Tokens.Space.s8).padding(.vertical, Tokens.Space.s3)
                .background(Capsule().fill(Color.primary.opacity(fill)))
                .opacity(enabled ? 1 : 0.5)
                .contentShape(Capsule())
                .onPointerOver { hovered = $0 }
                .animation(.easeOut(duration: 0.12), value: hovered)
        }

        private var fill: Double {
            guard enabled else { return 0.10 }
            return configuration.isPressed || isOpen ? 0.18 : hovered ? 0.14 : 0.10
        }
    }
}
