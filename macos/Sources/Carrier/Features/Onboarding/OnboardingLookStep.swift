import CarrierCore
import CarrierUI
import SwiftUI

/// Step 2: the color scheme, the accent and the theme, the pieces of Settings > Appearance over the same preferences, so the whole window changes as each is chosen.
struct OnboardingLookStep: View {
    let back: () -> Void
    let next: () -> Void
    @AppStorage(Preference.appearanceColorScheme) private var colorScheme
    @AppStorage(Preference.appearanceTheme) private var theme
    @AppStorage(Preference.appearanceAccent) private var accentName
    @Environment(\.colorScheme) private var scheme

    private var accent: Binding<AccentColor?> {
        Binding(get: { accentName.flatMap(AccentColor.init(rawValue:)) }, set: { accentName = $0?.rawValue })
    }

    /// What the two cards beside each other keep to, so the shorter one is as tall as the other.
    private static let groupHeight: CGFloat = 78

    var body: some View {
        VStack(spacing: Tokens.Space.none) {
            OnboardingIcon(size: 56).onboardingRise(0)
            OnboardingHeading(title: Copy.onboardingLookTitle(), lead: Copy.onboardingLookLead())
                .padding(.top, Tokens.Space.s16).onboardingRise(1)
            VStack(spacing: Tokens.Space.s14) {
                HStack(alignment: .top, spacing: Tokens.Space.s14) {
                    SettingsGroup(title: Copy.appearanceColorScheme()) {
                        OnboardingSchemeCards(choice: $colorScheme).frame(minHeight: Self.groupHeight)
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    SettingsGroup(title: Copy.onboardingAccent()) {
                        AccentSwatches(theme: theme, scheme: scheme == .dark ? .dark : .light, accent: accent)
                            .frame(maxWidth: .infinity, minHeight: Self.groupHeight)
                    }
                }
                SettingsGroup(title: Copy.pieceThemes()) {
                    OnboardingThemeStrip(
                        cells: Theme.allCases.map { ThemeCell(id: $0.rawValue, title: $0.title(), theme: $0) },
                        chosen: theme.rawValue, action: { theme = Theme(rawValue: $0) ?? theme })
                        .settingsFlushSides()
                        .padding(.vertical, Tokens.Space.s8)
                }
            }
            .padding(.top, Tokens.Space.s16).onboardingRise(2)
            OnboardingNav(back: back, next: next).padding(.top, Tokens.Space.s22).onboardingRise(3)
        }
    }
}
