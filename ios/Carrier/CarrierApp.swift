import CarrierCore
import CarrierUI
import SwiftUI

@main
struct CarrierApp: App {
    @State private var servers = PhoneServers()
    @State private var lock = AppLock()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            // the content is not drawn while locked, and the cover window (`LockWindow`) is above it and any sheet
            Root(servers: servers).themed()
                .opacity(lock.locked ? 0 : 1)
                .accessibilityHidden(lock.locked)
                .background(LockInstaller(lock: lock))
                .environment(lock)
        }
        // the WebSocket does not survive the background: the hosts are let go on leaving and read again, at once, on coming back
        .onChange(of: phase, initial: true) {
            servers.connections.foreground(phase != .background)
            // who is looking sets how often an open conversation reads when nothing is announced (`ConversationModel`): never while the app is away
            Viewing.shared.update(appActive: phase == .active, windowShown: phase != .background, asleep: false, lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled)
        }
    }
}

/// With no server the app opens on the onboarding, and with one on the sessions' screen. The onboarding stays until its last step, though the first server is added in the third.
private struct Root: View {
    let servers: PhoneServers
    @State private var onboarding: Bool
    @State private var list: SessionsList

    init(servers: PhoneServers) {
        self.servers = servers
        _list = State(initialValue: SessionsList(connections: servers.connections, store: servers.sidebarStore))
        _onboarding = State(initialValue: servers.connections.connections.isEmpty)
    }

    var body: some View {
        Group {
            if onboarding {
                OnboardingView(servers: servers) { withSmooth(0.35) { onboarding = false } }
            } else {
                SessionsScreen(servers: servers, list: list)
            }
        }
        // the last server is gone (the Servers view removes it): the app has nothing to show, so it starts again
        .onChange(of: servers.connections.connections.isEmpty) { _, none in if none { onboarding = true } }
    }
}
