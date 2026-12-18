#if os(macOS)
import CarrierCore
import SwiftUI

/// The box of a row that can be picked: empty, or filled with the accent and a check. It only draws: the button around it says what it is to VoiceOver.
public struct CheckMarkBox: View {
    let on: Bool
    @Environment(\.pieceTheme) private var theme

    public init(on: Bool) { self.on = on }

    public var body: some View {
        RoundedRectangle(cornerRadius: Tokens.Radius.tiny).strokeBorder(on ? theme.accent : Color.secondary.opacity(0.6), lineWidth: 1.2)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.tiny).fill(on ? theme.accent.mix(with: .black, by: 0.4) : .clear))
            .overlay { if on { Glyph(.check, size: 10, bold: true).foregroundStyle(.white) } }
            .frame(width: 16, height: 16).accessibilityHidden(true)
    }
}
#endif
