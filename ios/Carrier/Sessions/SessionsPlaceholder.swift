import CarrierCore
import CarrierUI
import SwiftUI

/// Where the app opens with a server added: the sessions' screen, a placeholder until the list exists. The server icon opens the Servers view.
struct SessionsPlaceholder: View {
    let servers: PhoneServers
    @State private var showServers = false

    var body: some View {
        NavigationStack {
            EmptyStateView(icon: .messages, title: Copy.phoneSessionsEmptyTitle(), line: Copy.phoneSessionsEmptyLine())
                .themedWindowBackground()
                .navigationTitle(Copy.phoneSessionsTitle())
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button { showServers = true } label: { Glyph(.server, size: 18) }
                            .accessibilityLabel(Copy.phoneServersLabel())
                    }
                }
        }
        .task { showServers = servers.fixtureMode && servers.script.open != nil }
        .sheet(isPresented: $showServers) { ServersView(servers: servers).themed() }
    }
}
