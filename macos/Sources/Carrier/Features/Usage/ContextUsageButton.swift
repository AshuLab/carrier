import CarrierCore
import CarrierUI
import SwiftUI

/// The ring beside the microphone: how full the session's context is (the outer ring) and how much of the account's 5h limit is used (the
/// inner one), in the colors of the Usage page's bars (the theme's accent, orange from 90 %). A click opens what it counts, with the
/// Usage page's own meters.
struct ContextUsageButton: View {
    let context: ContextUse?
    /// The session's account, as `providers.json` of its host names it: the limits are its own.
    let account: String
    /// The usage the session's host answered (`HostConnection.usage`): never another host's.
    let store: UsageStore
    /// The session's host when it is not This Mac, by name: its words name it, and the Usage page (This Mac's) is not offered for it.
    let hostName: String?
    /// Whether the agent is answering: its end asks the quotas again, since the turn spent some.
    let busy: Bool
    /// The session runs on a model of its host's machine: it has a context and no limits.
    let local: Bool
    /// A session that is still to begin has no context to tell: only the limits.
    var isNew = false
    @State private var open = false

    private var usage: AccountUsage? { local ? nil : accountUsage(account, in: store.quotas, now: Int(Date().timeIntervalSince1970 * 1000)) }

    var body: some View {
        let usage = usage
        let words = contextRingWords(context: context, usage: usage)
        Button { open.toggle() } label: { EmptyView() }
            .buttonStyle(ContextRingStyle(context: context?.share, limit: usage?.ringWindow?.shape.used, stale: usage?.stale == true, limited: local == false))
            .help(words)
            .accessibilityLabel(Copy.usageRingNone())
            .accessibilityValue(words)
            .popover(isPresented: $open, arrowEdge: .top) { ContextUsageDetail(context: context, account: account, store: store, hostName: hostName, usage: usage, local: local, isNew: isNew, close: { open = false }) }
            // asked when it appears, when a turn ends and when the popover opens, and never more than once a minute (the host's own)
            .task { await store.loadUnlessRecent() }
            .onChange(of: busy) { _, working in if working == false { Task { await store.loadUnlessRecent() } } }
            .onChange(of: open) { _, now in if now { Task { await store.loadUnlessRecent() } } }
    }
}

private struct ContextRingStyle: ButtonStyle {
    let context: Double?
    let limit: Double?
    let stale: Bool
    let limited: Bool

    func makeBody(configuration: Configuration) -> some View { Face(context: context, limit: limit, stale: stale, limited: limited, pressed: configuration.isPressed) }

    struct Face: View {
        let context: Double?
        let limit: Double?
        let stale: Bool
        let limited: Bool
        let pressed: Bool
        @State private var hovering = false

        var body: some View {
            ZStack {
                Ring(share: context, diameter: 20)
                // what the last check said stays, dimmer, while a later one was refused: the detail says it is stale
                if limited { Ring(share: limit, diameter: 12).opacity(stale ? 0.5 : 1) }
            }
            .frame(width: CarrierButtonStyle.Size.large.height, height: CarrierButtonStyle.Size.large.height)
            .background(Circle().fill(Color.secondary.opacity(pressed ? 0.2 : hovering ? 0.14 : 0)))
            .contentShape(Circle())
            .contentShape(.focusEffect, Circle())
            .onHover { hovering = $0 }
        }
    }
}

/// One ring: a track and the share of it in the accent, orange from 90 % as the Usage page's bars are. No share (not known yet) is the track alone.
private struct Ring: View {
    @Environment(\.pieceTheme) private var theme
    let share: Double?
    let diameter: CGFloat
    private let width: CGFloat = 2

    var body: some View {
        ZStack {
            Circle().stroke(Color.primary.opacity(0.12), lineWidth: width)
            if let share {
                Circle().trim(from: 0, to: max(share, 0.02))
                    .stroke(share >= 0.9 ? Color.orange : theme.accent, style: StrokeStyle(lineWidth: width, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
        }
        .frame(width: diameter, height: diameter)
        .animation(.easeOut(duration: 0.25), value: share)
    }
}

/// What the ring counts: the context with its tokens, then the account's meters, each with when it resets, then the way to
/// the Usage page. The popover is the system's, which is glass on its own.
private struct ContextUsageDetail: View {
    let context: ContextUse?
    let account: String
    let store: UsageStore
    let hostName: String?
    let usage: AccountUsage?
    let local: Bool
    let isNew: Bool
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s12) {
            if let context {
                if let share = context.share {
                    line(Copy.usageContext(), MeterShape(solid: share), detail: context.roomText())
                } else {
                    Text(Copy.chatContextTokens(count: context.text())).scaledFont(11).foregroundStyle(.secondary)
                }
            } else if isNew == false {
                Text(Copy.usageContextUnknown()).scaledFont(11).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if isNew == false { SettingsDivider() }
            if let usage {
                VStack(alignment: .leading, spacing: Tokens.Space.s10) {
                    HStack {
                        Text(Copy.usageLimitsOf(name: name)).scaledFont(11.5, weight: .medium).lineLimit(1)
                        Spacer(minLength: 0)
                        if usage.stale { Badge(Copy.usageStale(), tone: .warning) }
                    }
                    if let five = usage.five { line(QuotaKind.fiveHour.title(), five, detail: usage.resets[.fiveHour]) }
                    if let weekly = usage.weekly { line(QuotaKind.weekly.title(), weekly, detail: usage.resets[.weekly]) }
                    if let monthly = usage.monthly { line(QuotaKind.monthly.title(), monthly, detail: usage.resets[.monthly]) }
                }
            } else {
                Text(limitsWords).scaledFont(11).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            // the Usage page is This Mac's: for a session of another host it would show other numbers than the ones above
            if hostName == nil {
                SettingsDivider()
                HStack {
                    Spacer(minLength: 0)
                    Button(Copy.usageOpen()) { close(); WindowController.shared.showUsage() }.buttonStyle(CarrierButtonStyle())
                }
            }
        }
        .padding(Tokens.Space.s14).frame(width: 304)
    }

    private var name: String { store.quotas.first { $0.account == account }?.displayName ?? account }

    /// What is used of something, with what more there is to say under its bar.
    private func line(_ label: String, _ shape: MeterShape, detail: String?) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s3) {
            UsageMeterLine(label: label, shape: shape)
            if let detail { Text(detail).scaledFont(10.5).monospacedDigit().foregroundStyle(.secondary).padding(.leading, Tokens.Space.s54) }
        }
        .accessibilityElement(children: .combine)
    }

    /// Why there are no meters (`contextLimitsWords` decides).
    private var limitsWords: String {
        local ? Copy.usageLimitsLocal() : contextLimitsWords(account: account, quotas: store.quotas, failed: store.error != nil, checking: store.isLoading || store.snapshot == nil, host: hostName)
    }
}
