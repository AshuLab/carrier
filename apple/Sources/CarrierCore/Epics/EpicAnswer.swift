import Foundation
import Observation

// Answering an agent's question from the epic's page (docs/specs/fleet-timeline-and-answers.md, ADR 0116): what shows when, the draft
// of the box and the send. The view only draws it.

/// The `answer` of `resumeEpic`.
public struct EpicAnswer: Codable, Equatable, Sendable {
    public var text: String?
    public var option: String?
    /// Paths inside the sessions service's `pending` folder.
    public var files: [String]?
    /// On a disagreement: `author`, `reviewer` or `more`.
    public var side: String?

    public init(text: String? = nil, option: String? = nil, files: [String]? = nil, side: String? = nil) {
        (self.text, self.option, self.files, self.side) = (text, option, files, side)
    }
}

/// The question above the message box.
public struct AnswerPiece: Equatable {
    /// Tells one stop of an epic from the next, so a new one starts with an empty box.
    public var stop: String
    public var stage: String
    public var round: Int?
    public var title: String
    public var subtitle: String
    /// The agent's words, when they are not the title already.
    public var words: String?
    public var options: [PanelEpic.Option]
    /// On a disagreement, the side each option takes; empty for a question, whose options are the agent's own words.
    public var sides: [String] = []
    /// On a disagreement, the harness of the builder and of the reviewer it is with, when a session says so.
    public var both: [String] = []
    /// When the newest run started: an answer just sent is never older than it, so it sorts above the agent that asked.
    public var askedAt = 0
}

/// Lines a position shows before the person asks for all of it.
public let positionLines = 4

public func answerStop(_ epic: PanelEpic) -> String { String(epic.finishedAt ?? epic.stageSince) }

/// The stage an epic stopped in, as the engine names it, with the preparations and the lead's.
func stoppedStage(_ epic: PanelEpic) -> String { epic.preparing ?? (epic.lead == true ? "lead" : epic.stage?.rawValue ?? "ship") }

/// "The reviewer needs your answer".
func askerLine(stage: String, bundle: Bundle?, locale: Locale) -> String {
    let asker: Copy.EpicsAnswerTitle = switch stage {
    case "triage", "refine": .triage
    case "review": .review
    case "lead": .lead
    default: .other
    }
    return Copy.epicsAnswerTitle(stage: asker, bundle: bundle, locale: locale)
}

/// nil unless an agent waits for the person's words and the running engine can be told them.
public func answerPiece(
    _ epic: PanelEpic, sessions: SessionsReply?, canAnswer: Bool, running: Bool, bundle: Bundle? = nil, locale: Locale = .current
) -> AnswerPiece? {
    guard canAnswer, running, epic.status == .needsHuman else { return nil }
    let stage = stoppedStage(epic)
    let askedAt = sessions?.sessions.map(\.startedAt).max() ?? 0
    if ["review_limit", "lead_limit"].contains(epic.needsHumanKind) {
        // with nothing to choose between, the card's Resume is the way on
        guard let positions = epic.positions, positions.reviewer.blockers.isEmpty == false else { return nil }
        return disagreement(epic, positions, sessions: sessions?.sessions ?? [], stage: stage, askedAt: askedAt, bundle: bundle, locale: locale)
    }
    guard ["agent_needs_human", "triage_human"].contains(epic.needsHumanKind) else { return nil }
    // a triage that left it to a person says why in its session; the engine's reason tells them to go to GitHub
    let words = epic.needsHumanKind == "triage_human"
        ? sessions?.sessions.first { $0.stage == "triage" || $0.stage == "refine" }?.result?.summary ?? Copy.epicsAnswerTriageWords(bundle: bundle, locale: locale)
        : epic.shownNeedsHumanReason(bundle: bundle, locale: locale) ?? ""
    let options = epic.needsHumanOptions ?? []
    let short = options.isEmpty == false && words.count <= 120 && words.isEmpty == false && words.contains("\n") == false
    let stopped: Copy.EpicsAnswerStopped = switch stage {
    case "triage": .triage
    case "refine": .refine
    case "review": .review
    case "fix": .fix
    case "lead": .lead
    default: .other
    }
    let asks: Copy.EpicsAnswerAsks = switch stage {
    case "triage", "refine": .triage
    case "review": .review
    case "lead": .lead
    default: .other
    }
    return AnswerPiece(
        stop: answerStop(epic), stage: stage, round: epic.round,
        title: short ? words : askerLine(stage: stage, bundle: bundle, locale: locale),
        subtitle: options.isEmpty ? Copy.epicsAnswerStopped(stage: stopped, bundle: bundle, locale: locale) : Copy.epicsAnswerAsks(stage: asks, bundle: bundle, locale: locale),
        words: short || words.isEmpty ? nil : words, options: options, askedAt: askedAt
    )
}

private func disagreement(
    _ epic: PanelEpic, _ positions: PanelEpic.Positions, sessions: [SessionsReply.Session], stage: String, askedAt: Int, bundle: Bundle?, locale: Locale
) -> AnswerPiece {
    let reviewer = positions.reviewer
    let who: Copy.EpicsAnswerDisagreeTitle = reviewer.slot == "lead" ? .lead : .other
    let side: Copy.EpicsAnswerGoWith = reviewer.slot == "lead" ? .lead : reviewer.name != nil ? .named : .other
    let blockers = reviewer.blockers.count == 1 ? reviewer.blockers[0] : reviewer.blockers.map { "• " + $0 }.joined(separator: "\n")
    let builder = sessions.filter { ["ship", "fix"].contains($0.stage) }.max { $0.startedAt < $1.startedAt }
    let asker = sessions.filter { reviewer.slot == "lead" ? $0.stage == "lead" : $0.stage == "review" && ($0.reviewer ?? "reviewer") == reviewer.slot }.max { $0.startedAt < $1.startedAt }
    return AnswerPiece(
        stop: answerStop(epic), stage: stage, round: epic.round,
        title: Copy.epicsAnswerDisagreeTitle(who: who, bundle: bundle, locale: locale),
        subtitle: Copy.epicsAnswerDisagreeLimit(limit: epic.needsHumanKind == "lead_limit" ? .lead : .other, bundle: bundle, locale: locale),
        words: nil,
        options: [
            .init(title: Copy.epicsAnswerGoWith(who: side, name: reviewer.name ?? "", bundle: bundle, locale: locale), detail: blockers),
            .init(title: Copy.epicsAnswerSide(side: .author, bundle: bundle, locale: locale), detail: positions.author?.summary ?? Copy.epicsAnswerNoSummary(bundle: bundle, locale: locale)),
            .init(title: positions.more.map { Copy.epicsAnswerMore(count: $0, bundle: bundle, locale: locale) } ?? Copy.epicsAnswerSide(side: .more, bundle: bundle, locale: locale), detail: Copy.epicsAnswerMoreDetail(bundle: bundle, locale: locale)),
        ],
        sides: ["reviewer", "author", "more"], both: [builder, asker].compactMap { $0?.agent.harness }, askedAt: askedAt
    )
}

/// The engine's limits (`resumeAnswer` in src/control/server.ts).
public let answerTextLimit = 8000
public let answerFileLimit = 10
/// Longer than the engine takes to restart an epic: after it, a lost send that did not show up was not taken.
let answerConfirmWait = 60_000

/// What is typed for one stop of one epic.
@MainActor @Observable public final class AnswerBox: AttachmentBox {
    public enum Phase: Equatable {
        case idle
        case sending(since: Int)
        /// The connection was lost: another send waits until the engine's state says whether this one arrived.
        case unconfirmed(since: Int)
    }

    public let stop: String
    public var text = "" { didSet { changed() } }
    public var option: String? { didSet { changed() } }
    public var side: String? { didSet { changed() } }
    public var files: [AttachedFile] = [] { didSet { changed() } }
    public var minimized = false
    public internal(set) var phase = Phase.idle { didSet { changed() } }
    /// Why the last send did not go, in words.
    public internal(set) var problem: String?
    @ObservationIgnored var changed: () -> Void = {}
    @ObservationIgnored private let carrier: String
    @ObservationIgnored private let host: () -> (any SessionsHost)?
    @ObservationIgnored public private(set) lazy var uploads = AttachmentUploads(box: self, carrierFolder: carrier, host: host)

    init(stop: String, carrierFolder: String, host: @escaping () -> (any SessionsHost)?) {
        (self.stop, self.carrier, self.host) = (stop, carrierFolder, host)
    }

    private var typed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    public var hasDraft: Bool { typed.isEmpty == false || files.isEmpty == false }

    /// Why this cannot be sent as it is, said before it is sent.
    public func blocked(bundle: Bundle? = nil, locale: Locale = .current) -> String? {
        // the engine counts UTF-16 units
        let over = typed.utf16.count - answerTextLimit
        if over > 0 { return Copy.epicsAnswerTooLong(count: over, bundle: bundle, locale: locale) }
        if files.count > answerFileLimit { return Copy.epicsAnswerTooManyFiles(bundle: bundle, locale: locale) }
        if files.contains(where: { $0.problem != nil }) { return Copy.epicsAnswerBadFile(bundle: bundle, locale: locale) }
        return nil
    }

    public var canSend: Bool {
        phase == .idle && blocked() == nil && uploads.isUploading == false && (option != nil || side != nil || typed.isEmpty == false || files.isEmpty == false)
    }

    /// What is sent for this piece: on a disagreement, words with no side picked are a decision for both, which only a side makes the engine keep.
    func answer(to piece: AnswerPiece) -> EpicAnswer {
        EpicAnswer(text: typed.isEmpty ? nil : typed, option: option, files: files.isEmpty ? nil : files.map(\.path), side: side ?? (piece.sides.isEmpty ? nil : "more"))
    }
}

/// The drafts of the boxes, kept between runs, and what was sent and the engine has not listed yet.
@MainActor @Observable public final class EpicAnswers {
    public static let key = "epics.answerDrafts"
    public static let standard = EpicAnswers(
        defaults: .standard, carrierFolder: carrierFolder(environment: ProcessInfo.processInfo.environment, home: NSHomeDirectory()),
        host: { _ in HostConnections.shared.thisMac.client }
    )

    struct Stored: Codable {
        struct File: Codable {
            var path: String
            var source: String?
            var size: Int64?
            var copy: String?
            var copiedAt: Date?
        }

        var stop: String
        var text: String
        var option: String?
        var side: String?
        var files: [File]
        var sentAt: Int?
    }

    private struct Sent {
        var stop: String
        var answer: EpicReply.Answer
        /// Why the epic has not restarted on it yet.
        var note: String?
    }

    private var sent: [EpicRef: [Sent]] = [:]
    /// The epic whose box was asked for from outside its page: it takes the keyboard once.
    @ObservationIgnored private var asked: EpicRef?
    @ObservationIgnored private var boxes: [EpicRef: AnswerBox] = [:]
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let carrier: String
    /// The sessions service that takes the files of an epic's answer: its host's.
    @ObservationIgnored private let host: (EpicRef) -> (any SessionsHost)?

    public init(defaults: UserDefaults, carrierFolder: String, host: @escaping (EpicRef) -> (any SessionsHost)?) {
        (self.defaults, self.carrier, self.host) = (defaults, carrierFolder, host)
    }

    /// This Mac's epics keep the name they had before there were other hosts. No host's id or repository has a space.
    private func name(_ epic: EpicRef) -> String { (epic.host == ServerChoice.thisMacID ? "" : epic.host + " ") + "\(epic.repo)#\(epic.issue)" }

    private func host(ofKey key: String) -> String { key.contains(" ") ? String(key.prefix { $0 != " " }) : ServerChoice.thisMacID }

    private var stored: [String: Stored] {
        get {
            guard let data = defaults.data(forKey: Self.key) else { return [:] }
            do { return try JSONDecoder().decode([String: Stored].self, from: data) } catch {
                NSLog("Carrier: the answers being written could not be read: %@", String(describing: error))
                return [:]
            }
        }
        set {
            do { defaults.set(try JSONEncoder().encode(newValue), forKey: Self.key) } catch {
                NSLog("Carrier: the answer being written could not be saved: %@", String(describing: error))
            }
        }
    }

    /// The box of this stop: the one in memory, else the one saved; a draft of another stop is dropped.
    public func box(_ epic: EpicRef, stop: String) -> AnswerBox {
        if let box = boxes[epic], box.stop == stop { return box }
        let box = AnswerBox(stop: stop, carrierFolder: carrier, host: { [host] in host(epic) })
        boxes[epic] = box
        var again: [URL] = []
        if let saved = stored[name(epic)], saved.stop == stop {
            box.text = saved.text
            box.option = saved.option
            box.side = saved.side
            for file in saved.files {
                // one that was still going up starts again from where it was dropped
                guard let copy = file.copy, let copiedAt = file.copiedAt else {
                    again.append(URL(fileURLWithPath: file.source ?? file.path))
                    continue
                }
                var chip = AttachedFile(path: file.path, kind: attachmentKind(ofExtension: (file.path as NSString).pathExtension), size: file.size, id: file.source)
                chip.source = file.source
                chip.copy = HostCopy(id: copy, at: copiedAt)
                box.files.append(chip)
            }
            if let at = saved.sentAt { box.phase = .unconfirmed(since: at) }
        }
        box.changed = { [weak self, weak box] in if let self, let box, self.boxes[epic] === box { self.save(epic, box) } }
        if again.isEmpty == false { box.uploads.attach(again) }
        return box
    }

    private func save(_ epic: EpicRef, _ box: AnswerBox) {
        let sentAt: Int? = switch box.phase {
        case .idle: nil
        case .sending(let at), .unconfirmed(let at): at
        }
        let empty = box.text.isEmpty && box.option == nil && box.side == nil && box.files.isEmpty && sentAt == nil
        stored[name(epic)] = empty ? nil : Stored(
            stop: box.stop, text: box.text, option: box.option, side: box.side,
            files: box.files.map { .init(path: $0.path, source: $0.source, size: $0.size, copy: $0.copy?.id, copiedAt: $0.copy?.at) },
            sentAt: sentAt
        )
    }

    private func drop(_ epic: EpicRef) {
        boxes[epic] = nil
        stored[name(epic)] = nil
    }

    public func askFocus(_ epic: EpicRef) { asked = epic }

    public func isAsked(_ epic: EpicRef) -> Bool { asked == epic }

    public func takeFocus(_ epic: EpicRef) -> Bool {
        guard asked == epic else { return false }
        asked = nil
        return true
    }

    /// Whether this stop has its answer: the box goes although the snapshot still shows the epic stopped.
    public func answered(_ epic: EpicRef, stop: String) -> Bool { sent[epic]?.contains { $0.stop == stop } == true }

    /// The engine's words for an answer it saved and has not restarted the epic on yet.
    public func note(_ epic: EpicRef, stop: String) -> String? { sent[epic]?.last { $0.stop == stop }?.note }

    /// The request to send, or nil when it cannot go, one is on its way, or a file the host may have swept goes up again first.
    public func begin(_ box: AnswerBox, piece: AnswerPiece, at now: Int) -> EpicAnswer? {
        guard box.canSend, box.uploads.refreshStale() == false else { return nil }
        box.problem = nil
        box.phase = .sending(since: now)
        return box.answer(to: piece)
    }

    public func finished(_ epic: EpicRef, _ box: AnswerBox, piece: AnswerPiece, result: ResumeResult, host: String? = nil, bundle: Bundle? = nil, locale: Locale = .current) {
        guard case .sending(let at) = box.phase else { return }
        // the engine keeps the answer and restarts on it later: there is nothing to send again
        var result = result
        var note: String?
        if case .refused(let refusal) = result, refusal.has("resume.savedWhileStopping") || refusal.has("resume.savedNotRestarted") {
            (result, note) = (.resumed, refusal.shown(bundle: bundle, locale: locale))
        }
        switch result {
        case .resumed:
            let answer = box.answer(to: piece)
            took(epic, box, EpicReply.Answer(
                at: max(at, piece.askedAt), stage: piece.stage, round: piece.round, slot: nil, text: answer.text, option: answer.option, files: box.files.map(\.name),
                side: answer.side
            ), note: note)
        case .unanswered:
            box.phase = .unconfirmed(since: at)
        default:
            box.phase = .idle
            box.problem = resumeFailureWords(result, host: host, bundle: bundle, locale: locale)
        }
    }

    private func took(_ epic: EpicRef, _ box: AnswerBox, _ answer: EpicReply.Answer, note: String? = nil) {
        sent[epic, default: []].append(Sent(stop: box.stop, answer: answer, note: note))
        // the engine has its own copy of the files by now
        for file in box.files { box.uploads.remove(file) }
        drop(epic)
    }

    /// The reply's answers with the ones sent from here that it does not list yet.
    public func answers(_ epic: EpicRef, reply: EpicReply?) -> [EpicReply.Answer] {
        let listed = reply?.answers ?? []
        let ahead = (sent[epic] ?? []).map(\.answer).filter { mine in
            listed.contains { $0.at >= mine.at - 1000 && $0.stage == mine.stage && $0.text == mine.text && $0.option == mine.option && $0.side == mine.side } == false
        }
        return listed + ahead
    }

    /// Drops the drafts of `host`'s stops that are over, and ends the wait of a send whose reply was lost.
    public func settle(_ snapshot: PanelSnapshot, host: String = ServerChoice.thisMacID, replies: (EpicRef) -> EpicReply?, bundle: Bundle? = nil, locale: Locale = .current) {
        let active = Dictionary(snapshot.epics.map { (EpicRef(host: host, repo: $0.repo, issue: $0.issue), $0) }, uniquingKeysWith: { first, _ in first })
        let elsewhere = Set(
            (snapshot.queue.map { name(EpicRef(host: host, repo: $0.repo, issue: $0.issue)) }) + snapshot.done.map { name(EpicRef(host: host, repo: $0.repo, issue: $0.issue)) }
                + snapshot.finished.map { name(EpicRef(host: host, repo: $0.repo, issue: $0.issue)) })
        for (epic, box) in boxes where epic.host == host {
            // a send on its way ends by its own reply
            if case .sending = box.phase { continue }
            if case .unconfirmed(let at) = box.phase {
                if let listed = replies(epic)?.answers?.last(where: { $0.at >= at - 1000 }) {
                    took(epic, box, listed)
                } else if snapshot.now >= at + answerConfirmWait, let stuck = active[epic], stuck.status == .needsHuman, answerStop(stuck) == box.stop {
                    box.phase = .idle
                    box.problem = Copy.epicsAnswerNotTaken(bundle: bundle, locale: locale)
                }
            }
        }
        var kept = stored
        for (key, saved) in kept where self.host(ofKey: key) == host {
            if boxes.contains(where: { if name($0.key) == key, case .sending = $0.value.phase { true } else { false } }) { continue }
            let now = active.first { name($0.key) == key }?.value
            guard elsewhere.contains(key) || now.map({ $0.status != .needsHuman || answerStop($0) != saved.stop }) == true else { continue }
            kept[key] = nil
            boxes = boxes.filter { name($0.key) != key }
        }
        if kept.count != stored.count { stored = kept }
    }

    /// Drops what was written for the hosts that are not in `hosts` any more.
    public func keep(hosts: Set<String>) {
        boxes = boxes.filter { hosts.contains($0.key.host) }
        let kept = stored.filter { hosts.contains(host(ofKey: $0.key)) }
        if kept.count != stored.count { stored = kept }
    }
}
