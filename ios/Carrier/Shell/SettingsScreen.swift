import CarrierCore
import CarrierUI
import SwiftUI

/// The Settings tab: what belongs to this iPhone and not to a server, titled and searched as the other tabs. For now the Security group.
struct SettingsScreen: View {
    @State private var query = ""

    var body: some View {
        NavigationStack {
            List {
                if SecurityGroup.matches(query) {
                    SecurityGroup()
                } else {
                    ContentUnavailableView.search(text: query).listRowBackground(Color.clear)
                }
            }
            .listStyle(.insetGrouped)
            .screenTitle(Copy.phoneSettingsTitle())
            .searchable(text: $query, placement: .toolbar, prompt: Copy.phoneSettingsSearch())
            .searchToolbarBehavior(.minimize)
            .toolbar { DefaultToolbarItem(kind: .search, placement: .topBarTrailing) }
        }
    }
}
