import Foundation

/// What the chat host's session list says, for a person to act on:
/// - a live session that was working and now waits for an approval or an answer, or one that started another session which now waits (needs attention);
/// - one that stopped on a failure it did not have before: its preparation failed or its turn ended in an error (failed);
/// - one that was working and is idle without a failure (done).
/// A session the last list did not have, an archived one and any other change say nothing; the first list only seeds.
public final class ChatNotificationSource: NotificationSource {
    private let bundle: Bundle?
    private let locale: Locale
    private var previous: [SessionRow]?

    public init(bundle: Bundle? = nil, locale: Locale = .current) {
        self.bundle = bundle
        self.locale = locale
    }

    public func observe(_ sessions: [SessionRow]) -> Reading {
        let events = events(from: previous, to: sessions)
        previous = sessions
        return Reading(events: events, waiting: waiting(in: sessions))
    }

    func events(from previous: [SessionRow]?, to new: [SessionRow]) -> [AppNotification] {
        guard let previous else { return [] }
        let before = Dictionary(previous.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return new.compactMap { row in
            guard row.archived == false, let was = before[row.id] else { return nil }
            if let failure = row.failure {
                return was.failure == nil ? failed(row, failure) : nil
            }
            switch row.state {
            case .waiting where was.state == .working: return needsAttention(row)
            case .idle where was.state == .working: return done(row)
            default: return row.childrenWaiting > was.childrenWaiting ? childNeedsAttention(row) : nil
            }
        }
    }

    /// What waits for a person in `sessions`: each session that waits and the sessions its delegations started that wait. A session that waits and has
    /// children that wait is told once, so only the first of the two repeats.
    private func waiting(in sessions: [SessionRow]) -> [WaitingItem] {
        sessions.filter { $0.archived == false }.flatMap { row -> [WaitingItem] in
            var items: [WaitingItem] = []
            if row.state == .waiting { items.append(WaitingItem(key: "session \(row.id)", notification: needsAttention(row))) }
            if row.childrenWaiting > 0 {
                items.append(WaitingItem(key: "children \(row.id)", notification: row.state == .waiting ? nil : childNeedsAttention(row), weight: row.childrenWaiting))
            }
            return items
        }
    }

    private func needsAttention(_ row: SessionRow) -> AppNotification {
        AppNotification(
            .chatNeedsAttention, title: Copy.notificationSessionNeedsAttentionTitle(title: row.title, bundle: bundle, locale: locale),
            body: Copy.notificationSessionNeedsAttentionBody(bundle: bundle, locale: locale), subject: .session(row.id))
    }

    private func childNeedsAttention(_ row: SessionRow) -> AppNotification {
        AppNotification(
            .chatNeedsAttention, title: Copy.notificationSessionNeedsAttentionTitle(title: row.title, bundle: bundle, locale: locale),
            body: Copy.notificationSessionChildNeedsAttentionBody(bundle: bundle, locale: locale), subject: .session(row.id))
    }

    private func failed(_ row: SessionRow, _ failure: SessionStop) -> AppNotification {
        let body = switch failure {
        case .preparation: Copy.notificationSessionFailedPreparationBody(bundle: bundle, locale: locale)
        case .turn: Copy.notificationSessionFailedTurnBody(bundle: bundle, locale: locale)
        }
        return AppNotification(.chatFailed, title: Copy.notificationSessionFailedTitle(title: row.title, bundle: bundle, locale: locale), body: body, subject: .session(row.id))
    }

    private func done(_ row: SessionRow) -> AppNotification {
        AppNotification(
            .chatDone, title: Copy.notificationChatDoneTitle(title: row.title, bundle: bundle, locale: locale),
            body: Copy.notificationChatDoneBody(bundle: bundle, locale: locale), subject: .session(row.id))
    }
}
