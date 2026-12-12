import CarrierCore
import CarrierUI
import SwiftUI

/// The three color schemes as small pictures of a window, the chosen one with the accent's edge: Auto follows the Mac (a window half light and half dark), Light and Dark.
/// It reads and writes the real preference, so the whole window restyles as it is chosen.
struct OnboardingSchemeCards: View {
    @Binding var choice: ColorSchemeChoice

    var body: some View {
        let options: [(value: ColorSchemeChoice, title: String, look: Specimen.Look)] = [
            (.system, Copy.onboardingSchemeAuto(), .auto), (.light, Copy.choiceSchemeLight(), .light), (.dark, Copy.choiceSchemeDark(), .dark),
        ]
        return HStack(spacing: Tokens.Space.s8) {
            ForEach(options, id: \.value) { option in
                SchemeCard(title: option.title, look: option.look, chosen: choice == option.value) { choice = option.value }
            }
        }
        .accessibilityElement(children: .contain).accessibilityLabel(Copy.appearanceColorScheme())
    }
}

private struct SchemeCard: View {
    let title: String
    let look: Specimen.Look
    let chosen: Bool
    let action: () -> Void
    @Environment(\.pieceTheme) private var theme

    var body: some View {
        Button(action: action) {
            VStack(spacing: Tokens.Space.s6) {
                Specimen(look: look).frame(width: 64, height: 44)
                    .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.small).strokeBorder(chosen ? theme.accent : .clear, lineWidth: 2).padding(-Tokens.Space.s2))
                Text(title).scaledFont(12, weight: chosen ? .semibold : nil).foregroundStyle(chosen ? .primary : .secondary).lineLimit(1)
            }
            .padding(Tokens.Space.s4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title).accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

/// A window in miniature: a sidebar and a page. Its paper and ink are fixed, since it shows what a light and a dark window are whatever scheme the app is in now.
private struct Specimen: View {
    enum Look { case light, dark, auto }
    let look: Look

    var body: some View {
        ZStack {
            switch look {
            case .light: window(dark: false)
            case .dark: window(dark: true)
            case .auto:
                window(dark: true)
                window(dark: false).mask { HStack(spacing: Tokens.Space.none) { Rectangle(); Color.clear } }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.small))
        .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.small).strokeBorder(Color.primary.opacity(0.14), lineWidth: 1))
        .accessibilityHidden(true)
    }

    private func window(dark: Bool) -> some View {
        let ink = dark ? Color.white : Color.black
        return HStack(spacing: Tokens.Space.s3) {
            RoundedRectangle(cornerRadius: Tokens.Radius.hair).fill(ink.opacity(0.3)).frame(width: 14)
            RoundedRectangle(cornerRadius: Tokens.Radius.hair).fill(ink.opacity(0.16))
        }
        .padding(Tokens.Space.s4)
        .background {
            if dark { Color.black.overlay(Color.white.opacity(0.14)) } else { Color.white.overlay(Color.black.opacity(0.04)) }
        }
    }
}
