import CarrierCore
import SwiftUI

/// The main button of a tab's footer: a flat accent capsule, grey when it cannot be pressed, as tall as the others (`SecondaryCapsuleButtonStyle.height`). A button whose role is
/// `.destructive` (the Remove that confirms) is a red capsule.
public struct PrimaryCapsuleButtonStyle: ButtonStyle {
    /// The one button a screen is about (Start Carrier), bigger than a footer's.
    var large = false

    public init(large: Bool = false) { self.large = large }

    public func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration, large: large) }

    private struct Face: View {
        let configuration: ButtonStyleConfiguration
        let large: Bool
        @Environment(\.isEnabled) private var enabled
        @Environment(\.pieceTheme) private var theme

        var body: some View {
            configuration.label.scaledFont(large ? 15 : 12, weight: .semibold)
                .foregroundStyle(enabled ? Color.white : Color.secondary)
                .padding(.horizontal, large ? Tokens.Space.s24 : Tokens.Space.s12)
                .frame(minHeight: large ? 34 : SecondaryCapsuleButtonStyle.height)
                // the accent is a light pastel on the dark themes: darkened for the fill so the white label reads over any theme
                .background(Capsule().fill(enabled ? (configuration.role == .destructive ? Color.red.mix(with: .black, by: 0.15) : theme.accent.mix(with: .black, by: 0.4)) : Color.secondary.opacity(0.18)))
                .contentShape(Capsule())
                .shadow(color: .black.opacity(enabled ? 0.3 : 0), radius: 1, y: 1)
                .opacity(configuration.isPressed ? 0.8 : 1)
        }
    }
}
