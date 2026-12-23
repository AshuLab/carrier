import CarrierCore
import SwiftUI

/// The face of a button that opens a choice (the model picker's): no box, its words and `SelectChevron` after them as a system pop-up in a form has them,
/// a little dimmer under the pointer and when pressed. With a `capsule` height it is a glass capsule of that height, for a select that stands beside a large field.
public struct SelectButtonStyle: ButtonStyle {
    let capsule: CGFloat?

    public init(capsule: CGFloat? = nil) { self.capsule = capsule }
    public func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration, capsule: capsule) }

    private struct Face: View {
        let configuration: ButtonStyleConfiguration
        let capsule: CGFloat?
        @Environment(\.isEnabled) private var enabled
        @State private var hovered = false

        private var fill: Color { Color.primary.opacity(enabled ? (configuration.isPressed ? 0.14 : hovered ? 0.08 : 0) : 0) }

        var body: some View {
            face
                .opacity(enabled ? 1 : 0.5)
                .onPointerOver { hovered = $0 }
                .animation(.easeOut(duration: 0.12), value: hovered)
        }

        @ViewBuilder private var face: some View {
            if let capsule {
                configuration.label
                    .padding(.horizontal, Tokens.Space.s14)
                    .frame(height: capsule)
                    .background(Capsule().fill(fill))
                    .glassSurface(.regular.interactive(enabled), in: Capsule())
                    .contentShape(Capsule())
            } else {
                configuration.label
                    .padding(.vertical, Tokens.Space.s4).padding(.horizontal, Tokens.Space.s6)
                    // the box a pop-up has, shown only under the pointer (and a little more when pressed); the margin it takes is given back, so the
                    // word stays where it was and a row's right edge is the same with and without it
                    .background(RoundedRectangle(cornerRadius: Tokens.Radius.control, style: .continuous).fill(fill))
                    .padding(.horizontal, -Tokens.Space.s6)
                    .contentShape(Rectangle())
            }
        }
    }
}
