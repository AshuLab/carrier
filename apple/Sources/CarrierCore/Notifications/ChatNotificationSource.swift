import Foundation

/// One change of the sessions of the hosts, as the source takes it: what `change` says of its host (nil when only a switch changed: a host muted or unmuted) and how every host stands now.
public struct ChatUpdate {
    public var change: HostSessions?
    public var hosts: [HostLabel]

    public init(change: HostSessions? = nil, hosts: [HostLabel]) {
        self.change = change
        self.hosts = hosts
    }
}

/// What the sessions of every host say, for a person to act on (docs/adr/server/0078):
/// - a live session that was working and now waits for an approval or an answer, or one that started another session which now waits (needs attention);
/// - one that stopped on a failure it did not have before: its preparation failed or its turn ended in an error (failed);
/// - one that was working and is idle without a failure (done).
/// A session the last list of its host did not have, an archived one and any other change say nothing; the first list of a host only seeds.
///
/// Each host has its own memory: a host that does not answer keeps its last good rows, counts toward nothing meanwhile, and the next list is compared to those rows, so what was
/// already waiting does not notify again and a long outage says what happened meanwhile (more than three of a kind from one host are one banner that names it). A host removed or given a new
/// address is forgotten. A muted host keeps its memory but says nothing and counts nothing.
public final class ChatNotificationSource: NotificationSource {
    private struct HostMemory {
        var rows: [SessionRow]
        var stale: Bool
        /// `HostSessions.epoch` the rows were read at.
        var epoch: Int
    }

    /// How many session banners of one kind from one host in one go are too many: more than this become one banner.
    private static let bannersBeforeGrouping = 3

    private let muted: () -> Set<String>
    private let bundle: Bundle?
    private let locale: Locale
    /// The last good rows of each host that has been read, by host id.
    private var hostMemory: [String: HostMemory] = [:]
    /// How each host stands now, as the last update said: the names a banner uses.
    private var hostLabels: [HostLabel] = []
    /// What waits now, for the menu bar icon's dot: a call's session too, since the dot is what is left to say it once the call is over.
    public private(set) var sessionsWaiting = 0

    /// `muted` is the stored ids of the hosts muted (`AppPreferences.mutedHostIds`), read at each use.
    public init(muted: @escaping () -> Set<String> = { [] }, bundle: Bundle? = nil, locale: Locale = .current) {
        self.muted = muted
        self.bundle = bundle
        self.locale = locale
    }

    /// How every host stood at the last update.
    public var labels: [HostLabel] { hostLabels }

    public func observe(_ update: ChatUpdate) -> Reading {
        hostLabels = update.hosts
        let present = Set(update.hosts.map(\.id))
        hostMemory = hostMemory.filter { present.contains($0.key) }
        var due: [AppNotification] = []
        if let change = update.change {
            // a change of address is news whether or not the host has answered at the new one: what was kept of the old address is not its list
            if present.contains(change.host), hostMemory[change.host]?.epoch != change.epoch { hostMemory[change.host] = nil }
            // a muted host still updates its memory, so unmuting never banners what it held meanwhile, but it posts nothing
            let silenced = mutedHosts(muted(), among: update.hosts).contains(change.host)
            if change.read, present.contains(change.host) {
                if change.stale {
                    // a host that was never remembered has no good rows to keep: its stale list seeds nothing, on purpose (what it held then cannot be told from news), and the first fresh list after it is the seed
                    hostMemory[change.host]?.stale = true
                } else {
                    due = silenced ? [] : events(from: hostMemory[change.host]?.rows, to: change.active, hosts: update.hosts)
                    hostMemory[change.host] = HostMemory(rows: change.active, stale: false, epoch: change.epoch)
                }
            }
        }
        let mutedNow = mutedHosts(muted(), among: hostLabels)
        // what counts: listed rows of a host that answers and is not muted (the Dock badge's rule, `SessionRow.needsPerson`)
        let attending = answeringRows.filter { $0.listed && $0.stale == false && mutedNow.contains($0.host) == false }
        sessionsWaiting = attending.filter(\.needsPerson).count
        // a host that does not answer is not known to need nothing: its sessions keep their clock until it says so; those of a host that is gone are forgotten with it, and so are a muted host's
        let silent = hostMemory.filter { $0.value.stale && mutedNow.contains($0.key) == false }.keys.flatMap { ["session \($0)/", "children \($0)/"] }
        return Reading(events: due, waiting: waiting(in: attending.filter { $0.call == false }), keeping: silent)
    }

    /// The rows of the hosts that answered at their last read: the ones whose waiting sessions are news now. A host that does not answer counts nothing, as the status menu does.
    private var answeringRows: [SessionRow] { hostMemory.values.filter { $0.stale == false }.flatMap(\.rows) }

    /// What `new` earns against `previous`, the sessions of one host listed before and now; with no `previous` it only seeds. With more than one host in `hosts` a banner says in its body which host the session is on.
    func events(from previous: [SessionRow]?, to new: [SessionRow], hosts: [HostLabel] = []) -> [AppNotification] {
        guard let previous else { return [] }
        let before = Dictionary(previous.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        let found = new.compactMap { row -> AppNotification? in
            // a call says aloud, and on its own control, what it has to say
            guard row.archived == false, row.call == false, let was = before[row.key] else { return nil }
            if let failure = row.failure {
                return was.failure == nil ? failed(row, failure) : nil
            }
            switch row.state {
            case .waiting where was.state == .working: return needsAttention(row, hosts: hosts)
            case .idle where was.state == .working: return done(row, hosts: hosts)
            default: return row.childrenWaiting > was.childrenWaiting ? childNeedsAttention(row) : nil
            }
        }
        return grouped(found, hosts: hosts)
    }

    /// `notifications` with the session banners of a kind from a host that has more than three replaced by one that names the host and says how many; one to three keep their own banner.
    /// The hub uses it for the reminders due at once too, with the hosts as the last update left them.
    public func grouped(_ notifications: [AppNotification]) -> [AppNotification] { grouped(notifications, hosts: hostLabels) }

    private func grouped(_ notifications: [AppNotification], hosts: [HostLabel]) -> [AppNotification] {
        func groupKind(_ notification: AppNotification) -> NotificationKind? {
            notification.session != nil && (notification.kind == .chatNeedsAttention || notification.kind == .chatDone) ? notification.kind : nil
        }
        struct Group: Hashable { var host: String, kind: NotificationKind }
        let counts = Dictionary(grouping: notifications.compactMap { notification in groupKind(notification).flatMap { kind in notification.session.map { Group(host: $0.host, kind: kind) } } }, by: { $0 }).mapValues(\.count)
        var made: Set<Group> = []
        return notifications.compactMap { notification in
            guard let kind = groupKind(notification), let host = notification.session?.host else { return notification }
            let group = Group(host: host, kind: kind)
            guard counts[group, default: 0] > Self.bannersBeforeGrouping else { return notification }
            guard made.insert(group).inserted else { return nil }
            let (count, name) = (String(counts[group, default: 0]), hosts.first { $0.id == host }?.name ?? host)
            return kind == .chatNeedsAttention
                ? AppNotification(
                    .chatNeedsAttention, title: Copy.notificationSessionsNeedAttentionTitle(count: count, host: name, bundle: bundle, locale: locale),
                    body: Copy.notificationSessionsNeedAttentionBody(bundle: bundle, locale: locale))
                : AppNotification(
                    .chatDone, title: Copy.notificationSessionsDoneTitle(count: count, host: name, bundle: bundle, locale: locale),
                    body: Copy.notificationSessionsDoneBody(bundle: bundle, locale: locale))
        }
    }

    /// What waits for a person in `rows`: each session that waits and the sessions its delegations started that wait. A session that waits and has
    /// children that wait is told once, so only the first of the two repeats.
    private func waiting(in rows: [SessionRow]) -> [WaitingItem] {
        rows.flatMap { row -> [WaitingItem] in
            var items: [WaitingItem] = []
            if row.state == .waiting { items.append(WaitingItem(key: "session \(row.key.stored)", notification: needsAttention(row, hosts: hostLabels))) }
            if row.childrenWaiting > 0 {
                items.append(WaitingItem(key: "children \(row.key.stored)", notification: row.state == .waiting ? nil : childNeedsAttention(row), weight: row.childrenWaiting))
            }
            return items
        }
    }

    /// The host's name for the banner of one session: only with more than one host (as the status menu does), and only a host the labels list.
    private func bannerHost(_ row: SessionRow, in labels: [HostLabel]) -> String? {
        labels.severalHosts ? labels.first { $0.id == row.host }?.name : nil
    }

    private func needsAttention(_ row: SessionRow, hosts: [HostLabel]) -> AppNotification {
        let body = bannerHost(row, in: hosts).map { Copy.notificationSessionNeedsAttentionBodyOnHost(host: $0, bundle: bundle, locale: locale) }
            ?? Copy.notificationSessionNeedsAttentionBody(bundle: bundle, locale: locale)
        return AppNotification(
            .chatNeedsAttention, title: Copy.notificationSessionNeedsAttentionTitle(title: row.title, bundle: bundle, locale: locale), body: body, subject: .session(row.key))
    }

    private func childNeedsAttention(_ row: SessionRow) -> AppNotification {
        AppNotification(
            .chatNeedsAttention, title: Copy.notificationSessionNeedsAttentionTitle(title: row.title, bundle: bundle, locale: locale),
            body: Copy.notificationSessionChildNeedsAttentionBody(bundle: bundle, locale: locale), subject: .session(row.key))
    }

    private func failed(_ row: SessionRow, _ failure: SessionStop) -> AppNotification {
        let body = switch failure {
        case .preparation: Copy.notificationSessionFailedPreparationBody(bundle: bundle, locale: locale)
        case .turn: Copy.notificationSessionFailedTurnBody(bundle: bundle, locale: locale)
        }
        return AppNotification(.chatFailed, title: Copy.notificationSessionFailedTitle(title: row.title, bundle: bundle, locale: locale), body: body, subject: .session(row.key))
    }

    private func done(_ row: SessionRow, hosts: [HostLabel]) -> AppNotification {
        let body = bannerHost(row, in: hosts).map { Copy.notificationChatDoneBodyOnHost(host: $0, bundle: bundle, locale: locale) }
            ?? Copy.notificationChatDoneBody(bundle: bundle, locale: locale)
        return AppNotification(.chatDone, title: Copy.notificationChatDoneTitle(title: row.title, bundle: bundle, locale: locale), body: body, subject: .session(row.key))
    }
}
