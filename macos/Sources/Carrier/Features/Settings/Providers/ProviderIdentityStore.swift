import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// The icon, color and label of each account of each host, as the host says them (`HostOffers`, which a host's own connection keeps: docs/adr/server/0079). Every lookup names the host whose account it is: the host that owns the
/// session being drawn. A caller with only an agent's name and no session (a Settings page, which is This Mac's server's) says its own host explicitly; nothing here has a default host, and nothing here reads a file.
@MainActor struct ProviderIdentityStore {
    static let shared = ProviderIdentityStore()

    /// What `host` says it offers; nil while it has not said or when it is gone.
    func offers(host: String) -> HostOffers? { HostConnections.shared.offers(of: host) }

    /// The identity of the account `agent` (an agent, or an account) runs on at `host`; none when the host does not say.
    func identity(of agent: String, host: String) -> ProviderIdentity { offers(host: host)?.identity(of: agent) ?? .none }

    /// The short name of an account where there is little room: its label, else its display name, else the name it has always had.
    func shortName(of agent: String, host: String) -> String { offers(host: host)?.shortName(of: agent) ?? agent }

    /// The tool an agent runs on at `host` (`claude`, `codex`...), which its mark is looked up by; the agent's own name when the host does not say.
    func harness(of agent: String, host: String) -> String { offers(host: host)?.harness(of: agent) ?? agent }

    func markLook(of account: String, icon: String?, host: String) -> AccountMarkLook {
        offers(host: host)?.markLook(of: account, icon: icon) ?? accountMarkLook(of: account, identity: .none, tool: icon ?? account)
    }
}

extension AccountColor {
    /// The system's color of that name, which is its own for light and dark.
    var color: Color {
        switch self {
        case .red: .red
        case .orange: .orange
        case .yellow: .yellow
        case .green: .green
        case .teal: .teal
        case .blue: .blue
        case .purple: .purple
        case .pink: .pink
        case .mint: .mint
        case .cyan: .cyan
        case .indigo: .indigo
        case .brown: .brown
        case .gray: .gray
        }
    }
}

extension AccountMark {
    /// The mark of `account` (an account, or the chat agent that runs on it) at `host`, as that host's `providers.json` says: the icon it was given (a glyph or its first letter) or, with none, its tool's mark, in the color it was
    /// given or, with none, in the one around it. `icon` is what the tool's mark is looked up by when the account has no icon; the harness of the agent when not given. `host` is the host that owns the session, or This Mac's for a Settings page
    /// (`HostConnections.shared.thisMac.id`); a caller that has neither is about the server in use, until step 2 of docs/specs/server-front-door.md.
    @MainActor init(account: String, host: String, icon: String? = nil, size: CGFloat = 14) {
        let look = ProviderIdentityStore.shared.markLook(of: account, icon: icon, host: host)
        self.init(symbol: look.symbol, initials: look.initials, tool: look.tool, tint: look.color?.color, size: size)
    }
}
