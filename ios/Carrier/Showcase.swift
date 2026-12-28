import CarrierCore
import CarrierUI
import SwiftUI

/// Fixture mode's showcase that the `CarrierUI` pieces reach the phone (the theme, the icons, a card and the animations), reached from the bottom of the Remote Hosts tab; not a product screen.
struct Showcase: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.pieceTheme) private var theme
    @State private var open = true
    @State private var opened: Set<String> = []

    private static let picture = UIGraphicsImageRenderer(size: CGSize(width: 300, height: 600)).image { UIColor.systemTeal.setFill(); $0.fill(CGRect(x: 0, y: 0, width: 300, height: 600)) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Space.s16) {
                Text("Carrier").scaledFont(28, weight: .semibold)
                // the share sheet of another app, from here: the fake servers answer only while this app is in front
                ShareLink("Share a picture", item: Image(uiImage: Self.picture), preview: SharePreview("Picture"))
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
                section("Cards") {
                    VStack(spacing: Tokens.Space.s8) {
                        FoldCard(label: "Tool calls", open: open, toggle: { open.toggle() }, status: .done, summary: "2 steps", title: "Read the files") {
                            FoldCardRow(.call(label: "Read", subject: "CarrierApp.swift"), node: .icon(.file), result: "37 lines") {}
                            FoldCardRow(.thought("Checking the pieces"), node: .thought) {}
                        }
                        card("worked", title: "Worked", summary: "8 steps", time: .fixed(ms: 17_000)) {
                            FoldCardRow(.thought("The line has to be as tall as a finger, and the words must not move when the group opens."), node: .thought)
                            FoldCardRow(.call(label: "Bash", subject: "pnpm test --filter carrier"), node: .icon(.terminal), result: "done")
                            FoldCardRow(.call(label: "Read", subject: "src/login.ts"), node: .icon(.file), result: "failed", failed: true)
                        }
                        .foldAccessory {
                            AvatarGroup([AppIcon.sparkles, .terminal, .file], id: \.self, max: 4, size: AvatarSize(LogMetrics.node), shape: .circle, label: "Kinds of step", fill: .soft(.primary, opacity: 0.14)) { icon in
                                Avatar(size: AvatarSize(LogMetrics.node), shape: .circle, fill: .soft(.primary, opacity: 0.14)) { _ in Glyph(icon, size: LogMetrics.nodeGlyph, bold: true) }
                            }
                        }
                        card("failed", title: "Worked", summary: "18 steps", alert: "1 failed", time: .fixed(ms: 125_000)) {
                            FoldCardRow(.call(label: "Bash", subject: "pnpm build"), node: .icon(.terminal), result: "failed", failed: true)
                        }
                        FoldCard(label: "Working", open: false, toggle: {}, status: .running, summary: "· step 14", time: .fixed(ms: 12_000), live: FoldLive(), title: "Running pnpm test") { EmptyView() }
                        FoldCard(label: "Needs you", open: false, toggle: {}, status: .thinking, summary: "· step 3", live: FoldLive(waiting: true), title: "Waiting for your answer") { EmptyView() }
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

    private func card<Content: View>(_ key: String, title: String, summary: String, alert: String? = nil, time: FoldTime, @ViewBuilder content: () -> Content) -> FoldCard<Content> {
        FoldCard(label: title, open: opened.contains(key), toggle: { if opened.insert(key).inserted == false { opened.remove(key) } }, summary: summary, alert: alert, time: time, title: title, content: content)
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
