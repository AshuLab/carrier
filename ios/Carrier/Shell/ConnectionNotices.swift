import CarrierCore
import CarrierUI
import SwiftUI

extension EnvironmentValues {
    /// The sidebar beside this screen already says which hosts need the person.
    @Entry var sidebarSaysNotices = false
}

extension View {
    /// The one status capsule of a screen, at its top: about the servers shown in Sessions, or about `only` (a chat, a new session, a server's own page).
    /// `otherwise` is what it says while the servers have nothing to say; `hidden` while the screen already says it.
    func connectionCapsule(_ servers: PhoneServers, only: String? = nil, otherwise: String? = nil, hidden: Bool = false) -> some View {
        overlay(alignment: .top) {
            if hidden == false { ConnectionCapsule(servers: servers, only: only, otherwise: otherwise) }
        }
    }

    /// The capsule with room of its own, for a screen whose first line is at the top and would be covered. `otherwise` takes no room: it comes and goes at each opening.
    func connectionCapsuleAbove(_ servers: PhoneServers, only: String? = nil, otherwise: String? = nil, hidden: Bool = false) -> some View {
        safeAreaInset(edge: .top, spacing: 0) {
            if hidden == false { ConnectionCapsule(servers: servers, only: only, otherwise: otherwise) }
        }
    }

    /// A toast at the foot each time `count` grows: something the person asked for could not be done because the server does not answer.
    func offlineToast(_ count: Int) -> some View { modifier(OfflineToast(count: count)) }
}

private extension PhoneServers {
    func troubles(only: String?) -> [ServerTrouble] {
        connections.shown.filter { $0.isHidden == false || $0.id == only }.map { ServerTrouble($0) }
    }

    func notice(only: String?, now: Date) -> ConnectionNotice? {
        connectionNotice(troubles(only: only), only: only, tailscaleOn: Tailscale.isOn(fixture: fixtureMode), now: now)
    }
}

private struct ConnectionCapsule: View {
    let servers: PhoneServers
    let only: String?
    let otherwise: String?
    @State private var sheet = false
    /// On screen: a capsule under another screen says nothing to VoiceOver.
    @State private var visible = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.sidebarSaysNotices) private var sidebarSays

    var body: some View {
        // the words change by the second while a server has just dropped and by the minute after; nothing ticks while all is well
        let troubles = servers.troubles(only: only)
        let quiet = troubles.allSatisfy { $0.downSince == nil && $0.needsPerson == false }
        let fresh = troubles.contains { ($0.downSince?.timeIntervalSinceNow ?? -.infinity) > -60 }
        TimelineView(.periodic(from: .now, by: quiet ? 3600 : fresh ? 1 : 60)) { context in
            let notice = sidebarSays && only == nil ? nil : servers.notice(only: only, now: context.date)
            let text = notice?.words(now: context.date) ?? otherwise
            ZStack {
                if let text {
                    StatusCapsule(text, busy: notice.map { $0.kind == .reconnecting } ?? true, warning: notice?.isWarning ?? false, action: notice == nil ? nil : { sheet = true })
                        .transition(.opacity)
                }
            }
            .frame(height: notice == nil ? 0 : nil, alignment: .top)
            .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: text == nil)
            .onChange(of: notice?.kind) {
                if visible, let text, notice != nil { AccessibilityNotification.Announcement(text).post() }
            }
        }
        .onAppear { visible = true }
        .onDisappear { visible = false }
        .sheet(isPresented: $sheet) { ConnectionSheet(servers: servers, only: only).themed() }
    }
}

/// The way out of what the capsule says. With several servers that fail differently it lists them first.
private struct ConnectionSheet: View {
    let servers: PhoneServers
    let only: String?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    /// The server that was alone when the sheet opened: another failing does not take its page away, with what is typed in it.
    @State private var sole: String?
    @State private var path: [String] = []

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let notice = servers.notice(only: only, now: context.date)
            NavigationStack(path: $path) {
                page {
                    if let notice {
                        if let server = notice.servers.first(where: { $0.id == sole }) { detail(server) } else { content(notice, now: context.date) }
                    }
                }
                .navigationDestination(for: String.self) { id in
                    page {
                        if let server = servers.troubles(only: only).first(where: { $0.id == id }) { detail(server) }
                    }
                }
            }
            .onAppear { if let notice, notice.servers.count == 1, notice.kind != .tailscaleOff { sole = notice.servers.first?.id } }
            // a server that answers again leaves its page
            .onChange(of: notice?.servers.map(\.id) ?? []) { _, troubled in path.removeAll { troubled.contains($0) == false } }
            // the server answers again: there is nothing left to do here
            .onChange(of: notice == nil) { _, gone in if gone { dismiss() } }
        }
        .presentationDetents([.fraction(0.7), .large])
        .presentationDragIndicator(.visible)
    }

    private func page(@ViewBuilder _ content: () -> some View) -> some View {
        ScrollView { content().padding(Tokens.Space.s20).frame(maxWidth: .infinity) }
            .scrollBounceBehavior(.basedOnSize)
    }

    @ViewBuilder private func content(_ notice: ConnectionNotice, now: Date) -> some View {
        if notice.kind == .tailscaleOff {
            EmptyStateView(
                icon: .cloudOff, title: Copy.phoneNoticeTailscaleOff(), line: Copy.phoneNoticeTailscaleLine(),
                action: (Copy.phoneOpenTailscale(), { Tailscale.open(orElse: openURL) }), other: (Copy.phoneTryAgain(), { retry(notice.servers) }), actionStyle: .glass)
        } else if notice.servers.count == 1, let server = notice.servers.first {
            detail(server)
        } else if notice.kind == .several || notice.servers.contains(where: \.needsPerson) {
            list(notice, now: now)
        } else {
            EmptyStateView(
                icon: .cloudOff, title: Copy.phoneNoServerAnswersTitle(count: notice.servers.count), line: Copy.phoneNoServerAnswersLine(),
                action: (Copy.phoneTryAgain(), { retry(notice.servers) }), other: (Copy.phoneOpenTailscale(), { Tailscale.open(orElse: openURL) }), actionIcon: .refresh, actionStyle: .glass)
        }
    }

    private func list(_ notice: ConnectionNotice, now: Date) -> some View {
        VStack(spacing: Tokens.Space.s8) {
            Text(Copy.phoneNoticeSeveral(count: notice.servers.count)).scaledFont(22, weight: .bold).multilineTextAlignment(.center).padding(.bottom, Tokens.Space.s8)
            ForEach(notice.servers) { server in
                NavigationLink(value: server.id) {
                    HStack(spacing: Tokens.Space.s12) {
                        VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                            Text(server.name).scaledFont(15, weight: .medium).foregroundStyle(.primary)
                            Text(server.words(now: now)).scaledFont(13).foregroundStyle(server.needsPerson ? AnyShapeStyle(Color(Tokens.Status.attention)) : AnyShapeStyle(.secondary))
                        }
                        Spacer(minLength: Tokens.Space.s4)
                        Glyph(.chevronRight, size: 12).foregroundStyle(.tertiary).accessibilityHidden(true)
                    }
                    .padding(.horizontal, Tokens.Space.s16).padding(.vertical, Tokens.Space.s10).frame(minHeight: 44)
                    .background(RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous).fill(Color.primary.opacity(0.07)))
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder private func detail(_ server: ServerTrouble) -> some View {
        if let connection = servers.connections.connection(for: server.id), case .remote(let record) = connection.choice {
            switch server.standing {
            case .needsToken: TokenCard(record: record)
            case .blocked: EmptyStateView(icon: .hand, title: Copy.phoneServerBlocked(), line: Copy.phoneBlockedDetail(), tint: .orange)
            case .needsUpdate(let match): UpdateDetail(record: record, match: match)
            case .connected: EmptyView()
            case .checking, .notAnswering, .sessionsDown:
                EmptyStateView(
                    icon: .cloudOff, title: Copy.phoneNoticeReachTitle(name: server.name), line: server.standing == .sessionsDown ? server.standing.words() : Copy.phoneNoticeReachLine(),
                    action: (Copy.phoneTryAgain(), { retry([server]) }), other: (Copy.phoneOpenTailscale(), { Tailscale.open(orElse: openURL) }), actionIcon: .refresh, actionStyle: .glass)
            }
        }
    }

    private func retry(_ troubled: [ServerTrouble]) {
        for server in troubled {
            if let connection = servers.connections.connection(for: server.id) { Task { await connection.check() } }
        }
        dismiss()
    }
}

/// The update card with the versions the server says, read when it shows.
private struct UpdateDetail: View {
    let record: ServerRecord
    let match: ProtocolMatch
    @State private var info: ServerInfo?

    var body: some View {
        VersionNeededCard(name: record.name, match: match, info: info)
            .task { if case .differentVersion(_, let said) = await checkServer(record) { info = said } }
    }
}

private struct OfflineToast: ViewModifier {
    let count: Int
    @State private var shown = false
    @State private var visible = false

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if shown { Toast(Copy.phoneNoticeOfflineAction()).padding(.bottom, Tokens.Space.s16).transition(.opacity) }
            }
            .onChange(of: count) { old, new in
                guard new > old else { return }
                shown = true
                if visible { AccessibilityNotification.Announcement(Copy.phoneNoticeOfflineAction()).post() }
            }
            .task(id: count) {
                try? await Task.sleep(for: .seconds(3))
                if Task.isCancelled == false { shown = false }
            }
            .onAppear { visible = true }
            .onDisappear { visible = false }
    }
}
