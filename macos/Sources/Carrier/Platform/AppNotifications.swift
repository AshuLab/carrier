import AppKit
import CarrierCore

/// The app's notifications, wired: the one hub, the person's policy, the system's centre and the Dock badge, and the sources that watch the engine and
/// the chat host. This is the only place that knows all of them; a part of the app that has something to say uses `AppNotifications.hub.post`, and a
/// new source is one `let` here and one line where its states arrive (`AppDelegate`).
enum AppNotifications {
    static let hub = NotificationHub(
        centre: SystemNotificationCentre.shared, policy: .preferences(),
        setBadge: { NSApp.dockTile.badgeLabel = dockBadgeLabel(count: $0, devBuild: isDevBuild) },
        // the reminders due at once of a host that came back with many waiting are said once
        grouping: { chat.grouped($0) })

    /// The engine's snapshots: epics, problems and a stop nobody asked for.
    static let engine = EngineNotificationSource()
    /// The sessions of every host (docs/adr/server/0078), a muted host saying nothing.
    static let chat = ChatNotificationSource(muted: { AppPreferences().mutedHostIds })
    /// What the programs in the terminals ask to tell (OSC 9 and OSC 777).
    static let terminal = TerminalNotificationSource()

    static func react(to state: ConnectionState) { hub.feed(engine, state) }
    /// One host's sessions as they changed, with how every host stands now; the count of what needs a person goes to the menu bar icon's dot.
    static func react(toSessions change: HostSessions, hosts: [HostLabel]) { feedSessions(ChatUpdate(change: change, hosts: hosts)) }
    /// A switch or a host's mute changed: the Dock badge and the icon's dot count again.
    static func refreshSessions() { feedSessions(ChatUpdate(hosts: chat.labels)) }
    static func react(toTerminal notice: TerminalNoticeInput) { hub.feed(terminal, notice) }

    private static func feedSessions(_ update: ChatUpdate) {
        hub.feed(chat, update)
        IconController.shared?.setSessionsWaiting(chat.sessionsWaiting)
    }
}
