import SwiftUI

/// The radio at the start of a row that is the one in use of a few, drawn as the system draws its own but in the theme's accent (a native one takes the Mac's): a clear ring at rest, and a disc of the accent with a white dot on the chosen one.
public struct RadioButton: View {
    @Environment(\.pieceTheme) private var theme
    let name: String
    let on: Bool
    let action: () -> Void

    public init(name: String, on: Bool, action: @escaping () -> Void) { (self.name, self.on, self.action) = (name, on, action) }

    public var body: some View {
        Button(action: action) {
            ZStack {
                Circle().fill(on ? theme.accent : Color.primary.opacity(0.06))
                Circle().strokeBorder(Color.primary.opacity(on ? 0 : 0.55), lineWidth: 1.5)
                if on { Circle().fill(.white).frame(width: 6, height: 6) }
            }
            .frame(width: 16, height: 16).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel(name).accessibilityAddTraits(on ? .isSelected : [])
    }
}
