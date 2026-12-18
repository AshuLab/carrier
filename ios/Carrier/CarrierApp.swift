import CarrierCore
import CarrierUI
import SwiftUI

@main
struct CarrierApp: App {
    @State private var servers = PhoneServers()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            Showcase(servers: servers).themed()
        }
        // the WebSocket does not survive the background: the hosts are let go on leaving and read again, at once, on coming back
        .onChange(of: phase, initial: true) { servers.connections.foreground(phase != .background) }
    }
}

/// The one screen of the shell: a showcase that the `CarrierUI` pieces reach the phone (the theme, the icons, a card and the animations), under a debug list of the servers; not a product screen.
private struct Showcase: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.pieceTheme) private var theme
    @State private var open = true
    let servers: PhoneServers

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Space.s16) {
                Text("Carrier").scaledFont(28, weight: .semibold)
                section(servers.fixtureMode ? "Servers (fixture mode)" : "Servers") { ServersDebug(connections: servers.connections) }
                section("Theme") {
                    ThemeTile(theme: AppPreferences().theme, scheme: scheme == .dark ? .dark : .light)
                        .frame(maxWidth: 320)
                }
                section("Icons: Lucide") { icons(set: .lucide) }
                section("Icons: Tabler") { icons(set: .tabler) }
                section("Marks") {
                    HStack(spacing: Tokens.Space.s16) {
                        ProviderMark(name: "claude", size: 24)
                        ProviderMark(name: "codex", size: 24)
                        Avatar(initials: "AB", color: theme.accent, size: .lg, shape: .circle)
                        ProjectIcon(initials: "CA", color: theme.accent)
                        ProjectIcon(initials: "AS", color: ProjectIcon.palette[0], working: true)
                        Text("working ring").scaledFont(12).foregroundStyle(.secondary)
                    }
                }
                section("Card") {
                    FoldCard(label: "Tool calls", open: open, toggle: { open.toggle() }, status: .done, summary: "2 steps", title: "Read the files") {
                        FoldCardRow(.call(label: "Read", subject: "CarrierApp.swift"), node: .icon(.file)) {}
                        FoldCardRow(.thought("Checking the pieces"), node: .thought) {}
                    }
                }
                section("Animations") {
                    VStack(alignment: .leading, spacing: Tokens.Space.s16) {
                        HStack(spacing: Tokens.Space.s16) {
                            Text("Shimmer, a light over text").foregroundStyle(.secondary).modifier(Shimmer(active: true))
                            Twinkle()
                            SpinningRing(diameter: 20)
                        }
                        GlowEdge(color: .thought, waiting: false, moves: true)
                            .frame(height: 56)
                        SkeletonRow()
                    }
                }
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .themedWindowBackground()
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s8) {
            Text(title).scaledFont(13, weight: .semibold).foregroundStyle(.secondary)
            content()
        }
    }

    private func icons(set: IconSet) -> some View {
        var themed = theme
        themed.iconSet = set
        return HStack(spacing: Tokens.Space.s16) {
            ForEach([AppIcon.bell, .check, .clock, .code, .copy, .eye, .file, .cloud], id: \.self) { Glyph($0, size: 22) }
        }
        .environment(\.pieceTheme, themed)
    }
}
