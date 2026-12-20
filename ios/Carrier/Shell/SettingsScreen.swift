import CarrierCore
import CarrierUI
import SwiftUI

/// The Settings tab: what belongs to this iPhone and not to a server. For now the Security group, as it was in the Servers view.
struct SettingsScreen: View {
    var body: some View {
        NavigationStack {
            List { SecurityGroup() }
                .scrollContentBackground(.hidden)
                .themedWindowBackground()
                .navigationTitle(Copy.phoneSettingsTitle())
                .navigationSubtitle(Copy.phoneSettingsSubtitle())
                .tabBarRoot(.settings)
        }
    }
}
