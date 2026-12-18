import CarrierCore
import CarrierUI
import SwiftUI

@main
struct CarrierApp: App {
    var body: some Scene {
        WindowGroup {
            EmptyScreen().themed()
        }
    }
}

/// The one screen of the empty shell: the theme in force drawn by a `CarrierUI` piece, in the theme's window color and text.
private struct EmptyScreen: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: Tokens.Space.s16) {
            Text("Carrier").scaledFont(28, weight: .semibold)
            ThemeTile(theme: AppPreferences().theme, scheme: scheme == .dark ? .dark : .light)
                .frame(maxWidth: 320)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .themedWindowBackground()
    }
}
