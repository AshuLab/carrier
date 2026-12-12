import Foundation

// The vocabulary of notifications. Everything the app can tell the person is an `AppNotification` of one `NotificationKind`; who detects it, whether it
// is shown and how it is delivered are other files' business (docs/macos/notifications.md has the map).

/// What a notification is about, which a click opens.
public enum NotificationSubject: Equatable {
    case none
    case epic(EpicRef)
    /// A session of any host, by its key (docs/adr/server/0077).
    case session(SessionKey)
    /// A pane of a terminal, of a session or of an epic.
    case terminal(owner: TerminalOwner, pane: UUID)
}

/// The kinds of notification. A kind is the one place that says what is special about it: its switch in Settings, whether a reminder repeats it,
/// whether it shows with the app in front and whether it plays a sound. A new kind is a case here, a switch in `design/preferences.json` and the
/// copy; a source says when it happens (`NotificationSource`) or any part of the app posts it (`NotificationHub.post`).
public enum NotificationKind: String, CaseIterable, Sendable {
    case epicNeedsYou, epicReady, problem
    case chatNeedsAttention, chatDone, chatFailed
    case terminalNotice
    case keepAwakeEnded
    /// The one Settings sends from "Send a test".
    case test

    /// The switch in Settings › Notifications that turns it off; nil for one that is always told.
    public var preference: PreferenceKey<Bool>? {
        switch self {
        case .epicNeedsYou: Preference.notifyNeedsYou
        case .epicReady: Preference.notifyReadyForTest
        case .problem: Preference.notifyProblem
        case .chatNeedsAttention: Preference.notifyChatNeedsAttention
        case .chatDone: Preference.notifyChatDone
        case .chatFailed: Preference.notifyChatFailed
        case .terminalNotice: Preference.notifyTerminal
        case .keepAwakeEnded, .test: nil
        }
    }

    /// Whether "Remind me again" repeats it while it still stands. A kind that asks for a decision does; one that reports something does not.
    public var reminds: Bool {
        switch self {
        case .epicNeedsYou, .chatNeedsAttention: true
        case .epicReady, .problem, .chatDone, .chatFailed, .terminalNotice, .keepAwakeEnded, .test: false
        }
    }

    /// Whether its banner shows with the app in front whatever "only when Carrier is not in front" says: the answer to something the person just did.
    public var showsInFront: Bool {
        switch self {
        case .keepAwakeEnded, .test: true
        case .epicNeedsYou, .epicReady, .problem, .chatNeedsAttention, .chatDone, .chatFailed, .terminalNotice: false
        }
    }

    /// Whether its banner plays the sound, when the person has sound on.
    public var playsSound: Bool { self != .keepAwakeEnded }
}

/// A notification to show. `sound` and `quiet` are set by the hub's policy, not by who made it: `quiet` is posted inside the quiet hours (no banner and
/// no sound; it waits in the Notification Center).
public struct AppNotification: Equatable {
    public var kind: NotificationKind
    public var title: String
    public var body: String
    public var subject: NotificationSubject
    public var sound: Bool
    public var quiet: Bool

    public init(_ kind: NotificationKind, title: String, body: String, subject: NotificationSubject = .none, sound: Bool = true, quiet: Bool = false) {
        self.kind = kind
        self.title = title
        self.body = body
        self.subject = subject
        self.sound = sound
        self.quiet = quiet
    }

    public var isTest: Bool { kind == .test }
    public var always: Bool { kind.showsInFront }
    public var epic: EpicRef? { if case .epic(let epic) = subject { epic } else { nil } }
    public var session: SessionKey? { if case .session(let id) = subject { id } else { nil } }
    public var terminal: (owner: TerminalOwner, pane: UUID)? { if case .terminal(let owner, let pane) = subject { (owner, pane) } else { nil } }
}

/// The one Settings sends from "Send a test": it shows even while the window is in front.
public func testNotification(sound: Bool, quiet: Bool, bundle: Bundle? = nil, locale: Locale = .current) -> AppNotification {
    AppNotification(
        .test, title: Copy.notificationTestTitle(bundle: bundle, locale: locale), body: Copy.notificationTestBody(bundle: bundle, locale: locale),
        sound: sound, quiet: quiet
    )
}
