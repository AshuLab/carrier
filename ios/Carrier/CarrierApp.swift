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
        // the WebSocket does not survive the background: the hosts are let go on leaving and read again, at once and on new connections, on coming back
        .onChange(of: phase, initial: true) {
            servers.connections.foreground(phase != .background)
            servers.fleet.foreground(phase != .background)
            // who is looking sets how often an open conversation reads when nothing is announced (`ConversationModel`): never while the app is away
            Viewing.shared.update(appActive: phase == .active, windowShown: phase != .background, asleep: false, lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled)
        }
    }
}

/// With no server the app opens on the onboarding, and with one on the shell (the tab bar over Sessions, Fleet and Projects, and the side menu). The onboarding stays until its last step, though the first server is added in the second.
private struct Root: View {
    let servers: PhoneServers
    @State private var onboarding: Bool
    @State private var splash = Splash.wanted

    init(servers: PhoneServers) {
        self.servers = servers
        _onboarding = State(initialValue: servers.connections.connections.isEmpty)
    }

    var body: some View {
        Group {
            if onboarding {
                OnboardingView(servers: servers, splashing: splash) { withSmooth(0.35) { onboarding = false } }
            } else {
                RootShell(servers: servers)
                    .accessibilityHidden(splash)
                    .overlay { if splash { SplashCover().transition(.opacity) } }
            }
        }
        // once for each launch from closed: coming back keeps the state, so it never plays again
        .task {
            guard splash else { return }
            try? await Task.sleep(for: Splash.length)
            withAnimation(.easeOut(duration: 0.3)) { splash = false }
        }
        // the last server is gone (its page or the side menu removes it): the app has nothing to show, so it starts again
        .onChange(of: servers.connections.connections.isEmpty) { _, none in
            guard none else { return }
            onboarding = true
            // the shell, which does it for any other host, is gone with the last one
            servers.fleet.sync()
        }
    }
}
