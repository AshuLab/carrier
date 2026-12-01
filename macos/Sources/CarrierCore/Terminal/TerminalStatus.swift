import Foundation
import Observation

/// What Ghostty said the last command of a pane did, from its shell integration's marks: `exitCode` is nil when the shell gave none, `command` is the
/// title the shell had set for it (nil when it is the folder or empty) and `endedAt` is when the app heard of it.
public struct TerminalLastCommand: Equatable, Sendable {
    public var command: String?
    public var exitCode: Int?
    public var durationNanos: UInt64
    public var endedAt: Date

    public init(command: String?, exitCode: Int?, durationNanos: UInt64, endedAt: Date) {
        (self.command, self.exitCode, self.durationNanos, self.endedAt) = (command, exitCode, durationNanos, endedAt)
    }

    public var failed: Bool { (exitCode ?? 0) != 0 }
}

/// A Claude Code left waiting for the person, as `claude agents --json` says: `reason` is what it waits for (`permission prompt`), nil when it did not say.
public struct ClaudeWait: Equatable, Sendable {
    public var reason: String?

    public init(reason: String? = nil) { self.reason = reason }
}

/// Why a pane needs the person. A Claude Code that waits says what for; any other program only rang the bell or sent a desktop notification while its pane was
/// not focused, which claims nothing more than that it wants a look.
public enum TerminalNeed: Equatable, Sendable {
    case claude(reason: String?)
    case attention
}

/// What the status line of a pane is made from. `need` is filled by the Claude poll or by a bell and `runningSince` by the process sampler.
public struct TerminalPaneFacts: Equatable, Sendable {
    public var need: TerminalNeed?
    public var runningSince: Date?
    public var last: TerminalLastCommand?

    public init(need: TerminalNeed? = nil, runningSince: Date? = nil, last: TerminalLastCommand? = nil) {
        (self.need, self.runningSince, self.last) = (need, runningSince, last)
    }
}

/// The one line a row says about what its terminal did. Its cases are in order of weight, the heaviest last.
public struct TerminalStatus: Equatable, Sendable {
    public enum Kind: Int, Comparable, Sendable {
        case lastCommand, running, done, failed, needsYou
        public static func < (a: Kind, b: Kind) -> Bool { a.rawValue < b.rawValue }
    }

    public let kind: Kind
    /// The words of the line: `Needs you · permission prompt` (or `Needs attention`), `✗ exit 1 · 3m`, `Done · 2m`, `Running · 12m` or `✓ swift build · 2m`.
    public let text: String
    /// What a screen reader says: the symbols and the short times written out.
    public let spoken: String

    /// Whether it is told when the row is Small: only what needs the person.
    public var matters: Bool { kind >= .done }
}

/// The status of one pane, or nil when it has nothing to say. In order of weight: Needs you, failed, Done (a command ended while the person was
/// elsewhere: `unread`), Running, the last command. A pane marked unread with no command yet says Done alone.
public func terminalPaneStatus(
    _ facts: TerminalPaneFacts, unread: Bool, now: Date, time: TimeFormat = .stored(), bundle: Bundle? = nil
) -> TerminalStatus? {
    let locale = time.locale
    func ago(_ date: Date) -> String { timeText(date, now: now, format: time, bundle: bundle) }
    func spokenAgo(_ date: Date) -> String { spokenAge(date, now: now, locale: locale) }
    if let need = facts.need {
        let words: String
        switch need {
        case .claude(let reason?): words = Copy.terminalStatusNeedsYouReason(reason: reason, bundle: bundle, locale: locale)
        case .claude(nil): words = Copy.sessionStatusNeedsYou(bundle: bundle, locale: locale)
        case .attention: words = Copy.terminalStatusNeedsAttention(bundle: bundle, locale: locale)
        }
        return TerminalStatus(kind: .needsYou, text: words, spoken: words)
    }
    if let last = facts.last, let code = last.exitCode, last.failed {
        return TerminalStatus(
            kind: .failed, text: Copy.terminalStatusFailed(code: String(code), time: ago(last.endedAt), bundle: bundle, locale: locale),
            spoken: "\(Copy.terminalStatusFailedSpoken(code: String(code), bundle: bundle, locale: locale)), \(spokenAgo(last.endedAt))")
    }
    if unread {
        let done = Copy.sessionDone(bundle: bundle, locale: locale)
        guard let last = facts.last else { return TerminalStatus(kind: .done, text: done, spoken: done) }
        return TerminalStatus(
            kind: .done, text: Copy.terminalStatusDone(time: ago(last.endedAt), bundle: bundle, locale: locale), spoken: "\(done), \(spokenAgo(last.endedAt))")
    }
    if let since = facts.runningSince {
        return TerminalStatus(
            kind: .running, text: Copy.terminalStatusRunning(time: ago(since), bundle: bundle, locale: locale),
            spoken: "\(Copy.terminalStatusRunningWord(bundle: bundle, locale: locale)), \(spokenAgo(since))")
    }
    if let last = facts.last {
        let command = last.command ?? Copy.terminalStatusLastUnnamed(bundle: bundle, locale: locale)
        return TerminalStatus(
            kind: .lastCommand, text: Copy.terminalStatusLast(command: command, time: ago(last.endedAt), bundle: bundle, locale: locale),
            spoken: "\(Copy.terminalStatusLastSpoken(command: command, bundle: bundle, locale: locale)), \(spokenAgo(last.endedAt))")
    }
    return nil
}

/// The status of a terminal: the heaviest of its panes', the first of them (the active one) winning a tie.
public func terminalStatus(
    panes: [TerminalPaneFacts], unread: Bool, now: Date, time: TimeFormat = .stored(), bundle: Bundle? = nil
) -> TerminalStatus? {
    var best: TerminalStatus?
    // unread belongs to the panes that ended a command, or to the first one when none did (a terminal marked unread by hand)
    let anyLast = panes.contains { $0.last != nil }
    for facts in panes {
        let paneUnread = unread && (facts.last != nil || anyLast == false)
        guard let status = terminalPaneStatus(facts, unread: paneUnread, now: now, time: time, bundle: bundle) else { continue }
        if best == nil || status.kind > best!.kind { best = status }
    }
    return best
}

/// The terminals that need the person, failed or ended unread: the pills of a group's header.
public struct TerminalPills: Equatable, Sendable {
    public var needsYou = 0
    public var failed = 0
    public var done = 0

    /// The words of each pill that shows, for a screen reader.
    public func spoken(bundle: Bundle? = nil, locale: Locale = .current) -> [String] {
        (needsYou > 0 ? [Copy.terminalGroupPillNeedsYou(count: needsYou, bundle: bundle, locale: locale)] : [])
            + (failed > 0 ? [Copy.terminalGroupPillFailed(count: failed, bundle: bundle, locale: locale)] : [])
            + (done > 0 ? [Copy.terminalGroupPillDone(count: done, bundle: bundle, locale: locale)] : [])
    }
}

/// Which terminals are unread: a command ended in one while the person was looking elsewhere. It is the rule of `SessionSeen` (the one open is seen as
/// it moves, opening marks read) without its storage: it lives as long as the shells do, so nothing outlives the app.
public struct TerminalSeen: Equatable, Sendable {
    public private(set) var unread: Set<UUID> = []

    public init() {}

    /// A command ended in `terminal`; `viewing` is the one open on screen, which is seen as it moves.
    public mutating func commandFinished(in terminal: UUID, viewing: UUID?) {
        if terminal != viewing { unread.insert(terminal) }
    }

    /// Opening it marks it read.
    public mutating func open(_ terminal: UUID) { unread.remove(terminal) }

    /// Mark as Unread: not for the open one, which is read the moment it is looked at.
    public mutating func markUnread(_ terminal: UUID, viewing: UUID?) {
        if terminal != viewing { unread.insert(terminal) }
    }

    /// Forgets the terminals that are gone.
    public mutating func keep(_ known: Set<UUID>) { unread.formIntersection(known) }
}

/// What the rows read of what the shells said: the last command of each pane and which terminals are unread. Nothing here is saved, since a shell is new
/// on relaunch.
@MainActor @Observable
public final class TerminalStatusModel {
    /// By pane id.
    public private(set) var lastCommands: [UUID: TerminalLastCommand] = [:]
    /// By pane id: since when a program runs in its foreground, as the process sampler last saw it.
    public private(set) var runningSince: [UUID: Date] = [:]
    /// By pane id: a Claude Code that waits for the person, as the last poll of `claude agents --json` said.
    public private(set) var claudeWaits: [UUID: ClaudeWait] = [:]
    /// The panes where a program rang the bell or sent a notification while the pane was not focused, until it is focused.
    public private(set) var attention: Set<UUID> = []
    public private(set) var seen = TerminalSeen()
    /// The terminal open on screen, if any.
    public private(set) var viewing: UUID?

    public init() {}

    /// A command ended in `pane` of `terminal`. Ghostty has only said so when the pane's shell has its integration, so a pane that runs a command of
    /// its own never arrives here with an exit code and a pane that is not a terminal's is not listed.
    public func commandFinished(pane: UUID, terminal: UUID, exitCode: Int?, durationNanos: UInt64, command: String?, at date: Date = Date()) {
        lastCommands[pane] = TerminalLastCommand(command: command, exitCode: exitCode, durationNanos: durationNanos, endedAt: date)
        seen.commandFinished(in: terminal, viewing: viewing)
    }

    /// The terminal the person is looking at, nil when it is something else; looking at one marks it read.
    public func view(_ terminal: UUID?) {
        viewing = terminal
        if let terminal { seen.open(terminal) }
    }

    public func markUnread(_ terminal: UUID) { seen.markUnread(terminal, viewing: viewing) }

    public func isUnread(_ terminal: UUID) -> Bool { seen.unread.contains(terminal) }

    /// Mark as Unread is for every terminal but the open one.
    public func canMarkUnread(_ terminal: UUID) -> Bool { terminal != viewing }

    public func forget(pane: UUID) {
        lastCommands.removeValue(forKey: pane)
        runningSince.removeValue(forKey: pane)
        claudeWaits.removeValue(forKey: pane)
        attention.remove(pane)
    }

    /// The Claude poll's word on `pane`: its Claude waits for the person, or nothing does (it was answered, it ended, it never waited).
    public func setClaudeWait(_ wait: ClaudeWait?, pane: UUID) {
        if claudeWaits[pane] != wait { claudeWaits[pane] = wait }
    }

    /// A bell or a desktop notification came from `pane` while it was not focused; the pane being focused takes it back.
    public func setAttention(_ asking: Bool, pane: UUID) {
        if asking { attention.insert(pane) } else { attention.remove(pane) }
    }

    /// The process sampler's word on `pane`: a program runs in its foreground since a date, or none does.
    public func setRunning(since date: Date?, pane: UUID) {
        if runningSince[pane] != date { runningSince[pane] = date }
    }

    /// Leaves what belongs to the terminals and panes that still exist.
    public func keep(terminals: Set<UUID>, panes: Set<UUID>) {
        seen.keep(terminals)
        lastCommands = lastCommands.filter { panes.contains($0.key) }
        runningSince = runningSince.filter { panes.contains($0.key) }
        claudeWaits = claudeWaits.filter { panes.contains($0.key) }
        attention.formIntersection(panes)
    }

    /// Why `pane` needs the person: the Claude that waits, else a bell, else nothing.
    private func need(of pane: UUID) -> TerminalNeed? {
        if let wait = claudeWaits[pane] { return .claude(reason: wait.reason) }
        return attention.contains(pane) ? .attention : nil
    }

    /// The facts of each pane of a terminal, its active pane first.
    private func facts(of summary: StandaloneTerminalSummary) -> [TerminalPaneFacts] {
        let activeId = summary.activeTab.activePaneId
        let panes = summary.panes
        return (panes.filter { $0.id == activeId } + panes.filter { $0.id != activeId }).map { TerminalPaneFacts(need: need(of: $0.id), runningSince: runningSince[$0.id], last: lastCommands[$0.id]) }
    }

    public func status(of summary: StandaloneTerminalSummary, now: Date, time: TimeFormat = .stored(), bundle: Bundle? = nil) -> TerminalStatus? {
        terminalStatus(panes: facts(of: summary), unread: isUnread(summary.id), now: now, time: time, bundle: bundle)
    }

    /// The status of one split of `summary`, for its own row. The terminal's unread mark is on the panes that ended a command, or on its active pane when none did.
    public func status(
        ofPane pane: UUID, in summary: StandaloneTerminalSummary, now: Date, time: TimeFormat = .stored(), bundle: Bundle? = nil
    ) -> TerminalStatus? {
        let last = lastCommands[pane]
        let anyLast = summary.panes.contains { lastCommands[$0.id] != nil }
        let unread = isUnread(summary.id) && (last != nil || (anyLast == false && pane == summary.activeTab.activePaneId))
        return terminalPaneStatus(TerminalPaneFacts(need: need(of: pane), runningSince: runningSince[pane], last: last), unread: unread, now: now, time: time, bundle: bundle)
    }

    /// How many of these terminals need the person, failed or ended unread.
    public func pills(of terminals: [StandaloneTerminalSummary], now: Date = Date()) -> TerminalPills {
        var pills = TerminalPills()
        for terminal in terminals {
            switch status(of: terminal, now: now)?.kind {
            case .needsYou: pills.needsYou += 1
            case .failed: pills.failed += 1
            case .done: pills.done += 1
            case .running, .lastCommand, nil: break
            }
        }
        return pills
    }

    /// For `--fixture`: statuses made up, since no shell starts for its terminals.
    public func seed(lastCommands: [UUID: TerminalLastCommand], unread: Set<UUID>) {
        self.lastCommands = lastCommands
        for terminal in unread { seen.markUnread(terminal, viewing: nil) }
    }
}
