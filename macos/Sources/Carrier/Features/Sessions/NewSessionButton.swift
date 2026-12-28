import CarrierCore
import CarrierUI
import SwiftUI

/// The main action of the Sessions page: New session, and behind its arrow the scratch one (no project), which has no arrow to be behind where no host offers it.
/// The two halves share one accent glass, so they read as one button.
struct NewSessionButton: View {
    let begin: () -> Void
    let scratch: ScratchStart
    @Environment(\.pieceTheme) private var theme

    private static let size = CarrierButtonStyle.Size.regular

    var body: some View {
        if scratch.available {
            HStack(spacing: Tokens.Space.none) {
                Button(action: begin) {
                    buttonWords(Copy.sessionsNew(), icon: .plus, size: 11).scaledFont(13, weight: .medium)
                        .padding(.leading, Tokens.Space.s12).padding(.trailing, Tokens.Space.s8).frame(height: Self.size.height).contentShape(Rectangle())
                }
                .buttonStyle(.carrier(.bare, size: Self.size, corners: .capsule)).help(Copy.sessionsNew())
                Rectangle().fill(Color.white.opacity(0.25)).frame(width: 1, height: 14).accessibilityHidden(true)
                NativeMenuAnchor(sections: { [ways] }) { open in
                    Button(action: open) {
                        Glyph(.chevronDown, size: 10).padding(.leading, Tokens.Space.s6).padding(.trailing, Tokens.Space.s10).frame(height: Self.size.height).contentShape(Rectangle())
                    }
                    .buttonStyle(.carrier(.bare, size: Self.size, corners: .capsule)).help(Copy.hostMore()).accessibilityLabel(Copy.hostMore())
                }
            }
            .labelStyle(.titleAndIcon).foregroundStyle(.white)
            .glassSurface(.regular.tint(theme.accentGlass).interactive(), flat: theme.accentGlass, in: Capsule())
        } else {
            Button(action: begin) { buttonWords(Copy.sessionsNew(), icon: .plus, size: 11) }.buttonStyle(.carrier(.glass, size: Self.size)).help(Copy.sessionsNew())
        }
    }

    private var ways: [NativeMenuItem] {
        [
            NativeMenuItem(title: Copy.sessionsNew(), image: .symbol("plus"), action: begin),
            NativeMenuItem(title: Copy.sessionsNewScratch(), image: .symbol("pencil"), action: { scratch.start(nil) }),
        ]
    }
}
