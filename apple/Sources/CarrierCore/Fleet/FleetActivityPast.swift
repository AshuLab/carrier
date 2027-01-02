import Foundation

/// What the app remembers of the engine's earlier news for `fleetActivity`, since the engine does not say when an epic changed last nor when one that waited for its quota came to need the person.
/// It is told each snapshot, and a silence of the engine between two changes nothing of it.
public struct FleetActivityPast: Sendable {
    /// How long a wait that lost its time still counts as one: an epic resumed by hand loses it at once and runs up to half a minute later, when the engine's next check takes it.
    static let resumeTakes: TimeInterval = 45

    /// Where an epic is, as far as a change of it is an advance to show.
    private struct Step: Equatable {
        var stage: PanelEpic.Stage?
        var preparing: String?
        var lead = false
        var round: Int?
        var slices: PanelEpic.Slices?
        /// When it stopped or ended; nil while it runs.
        var endedAt: Int?
    }

    /// When an epic changed last: heard by the app, and said by the engine, which tells apart the ones that changed in the same news.
    struct Change {
        var heard: Date
        var began: Date
    }

    /// A wait for the quota that lost its time to go on.
    struct LostWait {
        var heard: Date
        var resumeAt: Int
    }

    /// The epics of the last news, by `epicKey`; nil before the first.
    private var epics: [String: (step: Step, change: Change)]?
    private var waits: [String: Int] = [:]
    /// By `stopKey`, until the epic is no longer in that stop.
    private(set) var lostWaits: [String: LostWait] = [:]

    public init() {}

    func change(of key: String) -> Change? { epics?[key]?.change }

    public mutating func hear(_ snapshot: PanelSnapshot, now: Date) {
        let before = epics
        var heard: [String: (step: Step, change: Change)] = [:]
        func note(_ key: String, _ step: Step, began: Date) {
            guard let last = before?[key] else {
                // of the first news nobody knows what changed last: the engine's time says it
                heard[key] = (step, Change(heard: before == nil ? began : now, began: began))
                return
            }
            // an engine that has just started has not read the slices yet: that it does not know them, or that it learns them, is no advance
            var (step, known) = (step, last.step)
            step.slices = step.slices ?? known.slices
            known.slices = known.slices ?? step.slices
            heard[key] = (step, step == known ? last.change : Change(heard: now, began: began))
        }
        for epic in snapshot.epics {
            let ended = epic.status == .running ? nil : epic.finishedAt ?? epic.stageSince
            note(
                epicKey(epic.repo, epic.issue), Step(stage: epic.stage, preparing: epic.preparing, lead: epic.lead == true, round: epic.round, slices: epic.slices, endedAt: ended),
                began: Date(ms: ended ?? epic.stageSince))
        }
        for done in snapshot.done { note(epicKey(done.repo, done.issue), Step(endedAt: done.finishedAt ?? 0), began: Date(ms: done.finishedAt ?? 0)) }
        epics = heard

        let asking = Set(snapshot.epics.filter(\.needsYou).map(stopKey))
        lostWaits = lostWaits.filter { asking.contains($0.key) }
        for (key, resumeAt) in waits where asking.contains(key) { lostWaits[key] = LostWait(heard: now, resumeAt: resumeAt) }
        waits = Dictionary(snapshot.epics.filter(\.isWaiting).map { (stopKey($0), $0.resumeAt ?? 0) }) { $1 }
    }
}

func epicKey(_ repo: String, _ issue: Int) -> String { "\(repo)#\(issue)" }

/// Tells one stop of an epic from its next, and from the other epics'.
func stopKey(_ epic: PanelEpic) -> String { "\(epicKey(epic.repo, epic.issue)) \(answerStop(epic))" }
