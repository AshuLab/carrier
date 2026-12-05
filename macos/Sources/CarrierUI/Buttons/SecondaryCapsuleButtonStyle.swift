import CarrierCore
import SwiftUI

/// Every other button of Settings: a quiet capsule in the neutral, so the one in the accent (`PrimaryCapsuleButtonStyle`: Done, Save) is
/// the only one that reads as the screen's main action. One size, 24 pt tall, with no border: it sits in the page instead of outlining itself.
/// A button whose role is `.destructive` (Remove, Delete) has its words in red. It carries words and no icon, unless the icon says something the
/// words do not (a check that turns, a download that advances).
public struct SecondaryCapsuleButtonStyle: ButtonStyle {
    /// The height of every button of Settings' pages.
    public static let height: CGFloat = 24

    public init() {}
    public func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration) }

    private struct Face: View {
        let configuration: ButtonStyleConfiguration
        @Environment(\.isEnabled) private var enabled
        @State private var hovered = false

        var body: some View {
            configuration.label.scaledFont(12, weight: .medium)
                .foregroundStyle(configuration.role == .destructive ? AnyShapeStyle(Color.red) : enabled ? AnyShapeStyle(Color.primary) : AnyShapeStyle(Color.secondary))
                .padding(.horizontal, Tokens.Space.s12).frame(minHeight: SecondaryCapsuleButtonStyle.height)
                .background(Capsule().fill(Color.primary.opacity(configuration.isPressed ? 0.2 : hovered ? 0.15 : 0.09)))
                .opacity(enabled ? 1 : 0.5)
                .contentShape(Capsule())
                .onPointerOver { hovered = $0 }
                .animation(.easeOut(duration: 0.12), value: hovered)
        }
    }
}
