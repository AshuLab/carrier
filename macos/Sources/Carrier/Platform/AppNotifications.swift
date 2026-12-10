import AppKit
import CarrierCore

/// The app's notifications, wired: the one hub, the person's policy, the system's centre and the Dock badge, and the sources that watch the engine and
/// the chat host. This is the only place that knows all of them; a part of the app that has something to say uses `AppNotifications.hub.post`, and a
/// new source is one `let` here and one line where its states arrive (`AppDelegate`).
enum AppNotifications {
    static let hub = NotificationHub(
        centre: SystemNotificationCentre.shared, policy: .preferences(),
        setBadge: { NSApp.dockTile.badgeLabel = $0 > 0 ? "\($0)" : nil })

    /// The engine's snapshots: epics, problems and a stop nobody asked for.
    static let engine = EngineNotificationSource()
    /// The chat host's session list.
    static let chat = ChatNotificationSource()
    /// What the programs in the terminals ask to tell (OSC 9 and OSC 777).
    static let terminal = TerminalNotificationSource()

    static func react(to state: ConnectionState) { hub.feed(engine, state) }
    static func react(toSessions rows: [SessionRow]) { hub.feed(chat, rows) }
    static func react(toTerminal notice: TerminalNoticeInput) { hub.feed(terminal, notice) }
}
