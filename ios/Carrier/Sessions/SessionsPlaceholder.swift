import CarrierCore
import CarrierUI
import SwiftUI

/// Where the app opens with a server added: the sessions' screen inside its navigation stack. The server icon opens the Servers view; for now it shows what each server says of itself.
struct SessionsPlaceholder: View {
    let servers: PhoneServers
    @State private var showServers = false

    var body: some View {
        NavigationStack {
            SessionsScreen(servers: servers, showServers: { showServers = true })
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button { showServers = true } label: { Glyph(.server, size: 18) }
                            .accessibilityLabel(Copy.phoneServersLabel())
                    }
                }
        }
        .sheet(isPresented: $showServers) {
            NavigationStack {
                Group {
                    if servers.fixtureMode { Showcase(servers: servers) } else { ScrollView { ServersDebug(connections: servers.connections).padding() } }
                }
                .navigationTitle(Copy.phoneServersLabel())
                .navigationBarTitleDisplayMode(.inline)
            }
            .themed()
        }
    }
}
