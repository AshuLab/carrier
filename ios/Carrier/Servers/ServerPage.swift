import CarrierCore
import CarrierUI
import SwiftUI

/// A host's page: who it is and how it stands, then what it is doing now, its accounts' limits and the doors to its sessions, projects, usage and network. The top bar calls it, edits it and starts a session on it.
/// One that does not answer says what to check; one that wants a token or an update shows that card. Color is kept for what needs the person.
struct ServerPage: View {
    let connection: HostConnection
    let servers: PhoneServers
    let list: SessionsList
    let picker: NewSessionPicker
    let checks: ServerChecks
    /// The host was removed from here: the stack leaves the page.
    let removed: () -> Void
    @Environment(\.openSession) private var openSession
    @Environment(\.openURL) private var openURL
    @Environment(\.pieceTheme) private var theme
    @State private var editing = false
    @Environment(\.shell) private var shell
    /// Try again is looking: the page stays as it was for a host that does not answer meanwhile.
    @State private var retrying = false
    @State private var weekCost: Double?
    @State private var users: HostUsers?
    /// The label column of the meters, which grows with the text size.
    @ScaledMetric(relativeTo: .caption) private var windowWidth: CGFloat = 46

    var body: some View {
        // the record is the registry's as it is now: a new name or icon reaches the connection in place
        if case .remote(let record) = connection.choice {
            page(record, ServerStanding(of: connection, check: checks.latest[connection.id]))
        }
    }

    private func page(_ record: ServerRecord, _ standing: ServerStanding) -> some View {
        let answers = if case .connected = standing { true } else { false }
        return TickingTimeline(every: 60) { context in
            ThemedList {
                header(record, standing, now: context.date)
                switch standing {
                case .needsToken:
                    Section { TokenCard(record: record) }.listRowBackground(Color.clear)
                case .blocked:
                    Section { EmptyStateView(icon: .hand, title: Copy.phoneServerBlocked(), line: Copy.phoneBlockedDetail(), tint: .orange) }.listRowBackground(Color.clear)
                case .needsUpdate(let match):
                    let info: ServerInfo? = if case .differentVersion(_, let said)? = checks.latest[connection.id] { said } else { nil }
                    Section { VersionNeededCard(name: record.name, match: match, info: info) }.listRowBackground(Color.clear)
                case .notAnswering, .sessionsDown:
                    trouble(record, standing)
                case .checking where retrying:
                    trouble(record, standing)
                case .connected, .checking:
                    now(context.date)
                    limits(context.date)
                    doors(record)
                }
                // wherever this host stands: the permissions are on the other hosts
                HostUsersGroup(record: record, users: $users).environment(\.settingsForm, true)
                switch standing {
                case .connected: foot(standing)
                case .checking where retrying == false: foot(standing)
                case .checking, .notAnswering, .sessionsDown: meta(record.fullAddress)
                case .needsToken, .blocked, .needsUpdate: EmptyView()
                }
            }
            .listStyle(.insetGrouped)
            .listSectionSpacing(Tokens.Space.s16)
            .contentMargins(.top, Tokens.Space.s8, for: .scrollContent)
        }
        .titleOnScroll(record.name)
        .readUsers(of: record, into: $users)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button { shell.call(record) } label: { Image(systemName: "phone") }.accessibilityLabel(Copy.callsStart()).disabled(answers == false)
                Button { editing = true } label: { Image(systemName: "slider.horizontal.3") }.accessibilityLabel(Copy.phoneEditHost())
                Button { shell.newSession(connection.id) } label: { Image(systemName: "square.and.pencil") }.accessibilityLabel(Copy.phoneNewSessionTitle()).disabled(answers == false)
            }
        }
        .sheet(isPresented: $editing) {
            EditHostSheet(record: record, needsToken: standing == .needsToken, openIcon: servers.fixtureMode && servers.script.open == .icon, openCalls: servers.fixtureMode && servers.script.open == .calls, removed: removed).themed()
        }
        .task(id: connection.reach) { await checks.look(connection) }
        .task(id: answers) {
            guard answers else { return }
            await connection.usage.loadUnlessRecent()
        }
        // shortcut: the row says nothing while its figure is not read (an older host has no `usage`); the Usage page says why
        .task(id: answers) {
            guard answers else { return }
            let week = UsageStore(host: connection.client)
            week.days = 7
            await week.load()
            weekCost = week.snapshot?.summary.costUsd
        }
        .task(id: answers) {
            guard answers, let projects = picker.projectsModel(for: connection.id) else { return }
            await projects.refresh()
            await projects.followNotices()
        }
        .task { if servers.fixtureMode, let open = servers.script.open, [.edit, .icon, .calls].contains(open) { editing = true } }
    }

    private func header(_ record: ServerRecord, _ standing: ServerStanding, now: Date) -> some View {
        Section {
            HStack(spacing: Tokens.Space.s14) {
                ServerTile(icon: record.icon, color: record.color, size: AvatarSize(48))
                VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                    Text(record.name).scaledFont(22, weight: .semibold).lineLimit(2)
                    HStack(spacing: Tokens.Space.s6) {
                        Circle().fill(standing.dot).frame(width: 6, height: 6).accessibilityHidden(true)
                        Text(standing.words(now: now)).scaledFont(13).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
        }
        .listRowBackground(Color.clear).listRowInsets(EdgeInsets(top: 0, leading: Tokens.Space.s4, bottom: 0, trailing: Tokens.Space.s4))
    }

    private func label(_ text: String) -> some View {
        Text(text).scaledFont(13).foregroundStyle(.secondary).textCase(nil)
    }

    // MARK: - Now

    /// This host's sessions that need the person or are working; nothing when there is none.
    @ViewBuilder private func now(_ date: Date) -> some View {
        let rows = hostNowSessions(list.allRows, host: connection.id, now: date)
        if rows.isEmpty == false {
            Section {
                ForEach(rows, id: \.key) { row in
                    let agent = agentName(connection.offers?.harness(of: row.agent) ?? row.agent)
                    Button { openSession(row.key) } label: {
                        HStack(spacing: Tokens.Space.s12) {
                            VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                                Text(row.title).scaledFont(15, weight: .medium).lineLimit(1)
                                Text("\(row.workspace) · \(agent)").scaledFont(12).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer(minLength: Tokens.Space.s4)
                            SessionPillView(pill: sessionPill(row, now: date))
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                }
            } header: {
                label(Copy.phoneHostNow())
            }
        }
    }

    // MARK: - Limits

    /// Each agent account's limits, from this host's own quotas. Reading and failing are a quiet line: the rest of the page does not wait.
    @ViewBuilder private func limits(_ date: Date) -> some View {
        let usage = connection.usage
        let accounts = hostLimits(usage.quotas, now: Int(date.timeIntervalSince1970 * 1000))
        if usage.loadedAt == nil || accounts.isEmpty == false {
            Section {
                if usage.loadedAt == nil {
                    Text(usage.error?.shown() ?? Copy.phoneHostLimitsReading()).scaledFont(13).foregroundStyle(.secondary)
                }
                ForEach(accounts) { account in limit(account) }
            } header: {
                label(Copy.phoneHostLimits())
            }
        }
    }

    private func limit(_ account: HostLimit) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s8) {
            HStack(spacing: Tokens.Space.s6) {
                Text(account.name).scaledFont(15, weight: .medium).lineLimit(1)
                if let plan = account.plan { Badge(plan, style: .outline, size: .small).fixedSize() }
                Spacer(minLength: Tokens.Space.s4)
                if account.stale { Badge(Copy.usageStale(), tone: .warning, size: .small).fixedSize() }
                if let summary = account.summary { Text(summary).scaledFont(12).foregroundStyle(.secondary).lineLimit(1) }
            }
            ForEach(account.meters, id: \.kind) { meter in
                HStack(spacing: Tokens.Space.s8) {
                    Text(meter.kind.title()).scaledFont(11).foregroundStyle(.secondary).lineLimit(1).frame(width: windowWidth, alignment: .leading)
                    QuotaBar(solid: meter.shape.solid, hatched: meter.shape.hatched, height: 5)
                    QuotaPercent(used: meter.shape.used).lineLimit(1).fixedSize().frame(minWidth: 32, alignment: .trailing)
                }
            }
        }
        .padding(.vertical, Tokens.Space.s2)
        .accessibilityElement(children: .combine)
    }

    // MARK: - The doors and the foot

    private func doors(_ record: ServerRecord) -> some View {
        let id = connection.id
        let projects = picker.sections.first { $0.id == id }?.projects.count
        let network = [HostNetwork(record.url).shortWords, checks.millis[id].map { Copy.phoneNetworkMs(ms: String($0)) }].compactMap { $0 }.joined(separator: " · ")
        return Section {
            door(Copy.phoneHostAllSessions(), "\(list.allRows.filter { $0.host == id && $0.archived == false }.count)", .sessions(id))
            fleet
            door(Copy.phoneProjectsTitle(), projects.map { "\($0)" }, .projects(id))
            door(Copy.phoneHostUsageWeek(), weekCost.map { usageMoney($0) }, .usage(id))
            door(Copy.phoneNetworkTitle(), network, .network(id))
        }
    }

    /// How Fleet goes on this host, and the way to its epics.
    @ViewBuilder private var fleet: some View {
        if let host = servers.fleet.host(connection.id)?.value {
            let row = FleetHostRow(host)
            let words = LabeledContent {
                Text(row.line).scaledFont(14).multilineTextAlignment(.trailing)
            } label: {
                Text(Copy.fleetName()).scaledFont(15)
            }
            if host.hasFleet {
                Button { shell.openFleet(connection.id) } label: {
                    HStack(spacing: Tokens.Space.s6) {
                        words
                        Glyph(.chevronRight, size: 12).foregroundStyle(.tertiary).accessibilityHidden(true)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                words
            }
        }
    }

    private func door(_ title: String, _ value: String?, _ route: ServersView.Route) -> some View {
        NavigationLink(value: route) {
            LabeledContent {
                Text(value ?? "").scaledFont(14).monospacedDigit()
            } label: {
                Text(title).scaledFont(15)
            }
        }
    }

    /// The computer's name and Carrier's version on it, small and grey.
    private func foot(_ standing: ServerStanding) -> some View {
        let version: String? = if case .connected(let version?) = standing { "Carrier \(version)" } else { nil }
        return meta([connection.computerName, version].compactMap { $0 }.joined(separator: " · "))
    }

    private func meta(_ text: String) -> some View {
        Section {} footer: {
            Text(text).scaledFont(12).foregroundStyle(.tertiary).textSelection(.enabled).multilineTextAlignment(.center).frame(maxWidth: .infinity)
        }
    }

    // MARK: - Not answering

    @ViewBuilder private func trouble(_ record: ServerRecord, _ standing: ServerStanding) -> some View {
        Section {
            VStack(alignment: .leading, spacing: Tokens.Space.s4) {
                Text(Copy.phoneHostCheckTitle()).scaledFont(15, weight: .semibold)
                Text(standing == .sessionsDown ? standing.words() : Copy.phoneHostCheckLine()).scaledFont(13).foregroundStyle(.secondary)
            }
            .padding(.vertical, Tokens.Space.s2)
            .accessibilityElement(children: .combine)
        }
        Section {
            Button { retry() } label: {
                action(Copy.phoneTryAgain()) { if retrying { ProgressView().controlSize(.small) } else { Glyph(.refresh, size: 18) } }
            }
            .disabled(retrying)
            Button { Tailscale.open(orElse: openURL) } label: {
                action(Copy.phoneOpenTailscale()) { TailscaleMark(color: theme.accent) }
            }
        }
    }

    private func action<Icon: View>(_ title: String, @ViewBuilder icon: () -> Icon) -> some View {
        HStack(spacing: Tokens.Space.s12) {
            icon().frame(width: 22)
            Text(title).scaledFont(15)
            Spacer()
        }
    }

    private func retry() {
        retrying = true
        Task {
            await connection.check()
            await checks.look(connection)
            retrying = false
        }
    }
}

extension HostNetwork {
    /// The words of a row that has little room.
    var shortWords: String {
        switch self {
        case .tailscale: Copy.phoneNetworkTailscaleShort()
        case .thisDevice: Copy.phoneNetworkThisDevice()
        case .tls: Copy.phoneNetworkTls()
        }
    }

    var words: String { self == .tailscale ? Copy.phoneNetworkTailscale() : shortWords }
}
