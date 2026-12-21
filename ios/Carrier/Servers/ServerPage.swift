import CarrierCore
import CarrierUI
import SwiftUI

/// A server's page: what the person changes (name, icon and color), what it says about itself (address, how it gets in, Carrier's version and protocol), and Reconnect, Hide from Sessions and Remove server.
/// The version and protocol are read from the server's `/info` when the page opens and again whenever its connection changes.
struct ServerPage: View {
    let connection: HostConnection
    let checks: ServerChecks
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ""
    @State private var reconnects = 0
    @State private var reconnecting = false
    @State private var removing: ServerRecord?
    @FocusState private var naming: Bool

    var body: some View {
        // the record is the registry's as it is now: a new name or icon reaches the connection in place
        if case .remote(let record) = connection.choice {
            let standing = ServerStanding(of: connection, check: checks.latest[connection.id])
            List {
                header(record, standing)
                state(record, standing)
                Section {
                    LabeledContent(Copy.phoneServerName()) {
                        TextField(record.shownAddress, text: $draft)
                            .multilineTextAlignment(.trailing).focused($naming).submitLabel(.done).onSubmit { commitName(record) }
                            .onChange(of: draft) { draft = String(draft.prefix(100)) }
                    }
                    NavigationLink(value: ServerIconColorPicker.Route(id: connection.id)) {
                        LabeledContent(Copy.phoneServerIconColor()) {
                            ServerGlyph(icon: record.icon, size: 18).foregroundStyle(record.color?.textColor ?? Color.secondary).accessibilityHidden(true)
                        }
                    }
                    LabeledContent(Copy.phoneServerAddress()) { Text(record.fullAddress).codeFont(13).textSelection(.enabled) }
                }
                .listRowBackground(ServersView.card)
                Section {
                    LabeledContent(Copy.phoneServerSignsIn()) {
                        HStack(spacing: Tokens.Space.s4) {
                            if hasToken(record) == false { Glyph(.shieldCheck, size: 13) }
                            Text(hasToken(record) ? Copy.phoneServerSignsInToken() : Copy.phoneServerSignsInDevice())
                        }
                    }
                    LabeledContent(Copy.phoneServerCarrier()) { carrier(standing) }
                }
                .listRowBackground(ServersView.card)
                Section {
                    Button { reconnect() } label: { action(.refresh, Copy.phoneServerReconnect(), busy: reconnecting) }.disabled(reconnecting)
                    Button { ServerRegistry.shared.setHidden(!record.hidden, for: record) } label: {
                        action(record.hidden ? .eye : .eyeOff, record.hidden ? Copy.phoneServerShow() : Copy.phoneServerHide())
                    }
                    Button(role: .destructive) { removing = record } label: { action(.trash, Copy.phoneServerRemove()) }
                } footer: {
                    Text(Copy.phoneServerHideNote())
                }
                .listRowBackground(ServersView.card)
            }
            .scrollContentBackground(.hidden)
            .themedWindowBackground()
            .navigationTitle(record.name)
            .navigationBarTitleDisplayMode(.inline)
            .onAppear { draft = record.name }
            .onChange(of: naming) { _, now in if now == false { commitName(record) } }
            .onChange(of: record.name) { _, name in if naming == false { draft = name } }
            .task(id: connection.reach) { await checks.look(connection) }
            .sensoryFeedback(.success, trigger: reconnects)
            .removeConfirmation($removing) { dismiss() }
        }
    }

    /// What the person has to do about the server, as a state of its own: a token to give, or which side to update.
    @ViewBuilder private func state(_ record: ServerRecord, _ standing: ServerStanding) -> some View {
        switch standing {
        case .needsToken:
            Section { TokenCard(record: record) }.listRowBackground(Color.clear)
        case .blocked:
            Section { EmptyStateView(icon: .hand, title: Copy.phoneServerBlocked(), line: Copy.phoneBlockedDetail(), size: .compact, tint: .orange) }.listRowBackground(Color.clear)
        case .needsUpdate(let match):
            let info: ServerInfo? = if case .differentVersion(_, let said)? = checks.latest[connection.id] { said } else { nil }
            Section { VersionNeededCard(name: record.name, match: match, info: info) }.listRowBackground(Color.clear)
        default:
            EmptyView()
        }
    }

    private func header(_ record: ServerRecord, _ standing: ServerStanding) -> some View {
        Section {
            VStack(spacing: Tokens.Space.s8) {
                ServerTile(icon: record.icon, color: record.color, size: AvatarSize(64))
                Badge(tone: standing.tone) { Text(standing.words()) }
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
        }
        .listRowBackground(Color.clear)
    }

    @ViewBuilder private func carrier(_ standing: ServerStanding) -> some View {
        switch checks.latest[connection.id] {
        case .answered(let info)?, .differentVersion(_, let info?)?:
            Text(Copy.phoneServerVersionProtocol(version: info.version, level: String(info.protocolVersion)))
        case nil: ProgressView()
        default:
            if case .connected(let version?) = standing { Text(version) } else { Text("—").foregroundStyle(.tertiary) }
        }
    }

    private func action(_ icon: AppIcon, _ title: String, busy: Bool = false) -> some View {
        HStack(spacing: Tokens.Space.s12) {
            Glyph(icon, size: 18).frame(width: 24)
            Text(title)
            Spacer()
            if busy { ProgressView() }
        }
    }

    private func hasToken(_ record: ServerRecord) -> Bool { ServerRegistry.shared.hasToken(for: record) }

    /// An empty name is the server's host, as when it is added: the field shows what was kept.
    private func commitName(_ record: ServerRecord) {
        guard draft != record.name else { return }
        try? ServerRegistry.shared.setName(draft, for: record)
        if case .remote(let kept) = connection.choice { draft = kept.name }
    }

    private func reconnect() {
        reconnecting = true
        Task {
            await connection.check()
            await checks.look(connection)
            reconnects += 1
            reconnecting = false
        }
    }
}

extension ServerStanding {
    /// The badge's tone under a server's tile.
    var tone: BadgeTone {
        switch self {
        case .connected: .success
        case .checking: .neutral
        default: .warning
        }
    }
}
