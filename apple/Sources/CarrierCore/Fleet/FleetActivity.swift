import Foundation

// What the Fleet activity shows, decided from a snapshot (docs/macos/fleet.md#the-fleet-activity). The extension that draws it gets this value and decides nothing.

/// What the activity shows now. Plain and small: macOS carries it to another process and takes at most 4 KB.
public struct FleetActivityContent: Codable, Hashable, Sendable {
    /// The colour of a step, by what it means; the view has the colour itself.
    public enum Tone: String, Codable, Hashable, Sendable {
        case working
    }

    /// What is left of it beside another app's activity.
    public enum Narrow: Codable, Hashable, Sendable {
        /// An SF Symbol, drawn after the mark.
        case symbol(String)
        /// A count that fits only without the mark ("3/5").
        case count(String)
    }

    public struct Epic: Codable, Hashable, Sendable {
        /// The repository's name, never its owner.
        public var repo: String
        public var title: String
        /// The step in a word ("Review 2"), which closed is all there is to read: it names no project and no epic.
        public var step: String
        public var narrow: Narrow
        public var tone: Tone
        /// What is being done, as the epic's timeline says it.
        public var line: String
    }

    /// The epic the closed and the narrow forms speak of.
    public var lead: Epic
}

/// What the activity shows, and until when it can be believed with no news.
public struct FleetActivity: Equatable, Sendable {
    /// Half of the longest life macOS gives an activity. An epic can stay for hours in one step and nothing is sent meanwhile, so a shorter one would grey an activity that is right.
    static let believed: TimeInterval = 4 * 60 * 60

    public var content: FleetActivityContent
    /// When macOS marks it as old, which is all that says so if Carrier died.
    public var staleAt: Date
}

/// nil when no epic is under way: there is no activity then. With several it is the one that entered its step last.
public func fleetActivity(_ snapshot: PanelSnapshot, now: Date, bundle: Bundle? = nil, locale: Locale = .current) -> FleetActivity? {
    guard let epic = snapshot.epics.filter({ $0.status == .running }).max(by: { $0.stageSince < $1.stageSince }) else { return nil }
    return FleetActivity(content: FleetActivityContent(lead: running(epic, bundle: bundle, locale: locale)), staleAt: now.addingTimeInterval(FleetActivity.believed))
}

private func running(_ epic: PanelEpic, bundle: Bundle?, locale: Locale) -> FleetActivityContent.Epic {
    func noun(_ kind: Copy.EpicsTimelineNoun) -> String { Copy.epicsTimelineNoun(kind: kind, bundle: bundle, locale: locale) }
    let (step, narrow, line): (String, FleetActivityContent.Narrow, String) =
        if epic.preparing == "triage" {
            (noun(.triage), .symbol("line.3.horizontal.decrease"), Copy.epicsTimelineDeciding(bundle: bundle, locale: locale))
        } else if epic.preparing == "refine" {
            (noun(.refine), .symbol("pencil"), Copy.epicsTimelineSettling(bundle: bundle, locale: locale))
        } else if epic.lead == true {
            (Copy.fleetActivityFinal(bundle: bundle, locale: locale), .symbol("magnifyingglass"), Copy.epicsTimelineLookingWhole(bundle: bundle, locale: locale))
        } else if epic.stage == .fix {
            (
                Copy.epicsTimelineVerb(kind: .fix, bundle: bundle, locale: locale), .symbol("wrench.adjustable.fill"),
                // no blockers is the pass after an approval, for the suggestions, which the snapshot does not count
                epic.blockers > 0 ? Copy.epicsTimelineFixing(count: epic.blockers, bundle: bundle, locale: locale) : Copy.epicsTimelineAttending(count: 0, bundle: bundle, locale: locale)
            )
        } else if epic.stage == .review {
            (
                Copy.epicsTimelineReview(number: epic.round ?? 1, bundle: bundle, locale: locale), .symbol("eye.fill"),
                (epic.round ?? 1) > 1 ? Copy.epicsTimelineCheckingFixes(count: epic.blockers, bundle: bundle, locale: locale) : Copy.epicsTimelineLooking(bundle: bundle, locale: locale)
            )
        } else if let slices = epic.slices, let count = slicesBadge(slices) {
            (
                Copy.fleetActivityBuildSlices(done: slices.done, total: slices.total, bundle: bundle, locale: locale), .count(count),
                Copy.epicsTimelineBuildingSlices(done: slices.done, total: slices.total, bundle: bundle, locale: locale)
            )
        } else {
            (noun(.build), .symbol("hammer.fill"), Copy.epicsTimelineMaking(bundle: bundle, locale: locale))
        }
    let repo = shortName(epic.repo)
    return .init(
        repo: cut(repo, bytes: 200), title: cut(epic.title.flatMap { $0.isEmpty ? nil : $0 } ?? "\(repo) #\(epic.issue)", bytes: 600),
        step: step, narrow: narrow, tone: .working, line: line
    )
}

/// `text` in at most `bytes` of UTF-8, which is what the limit of 4 KB counts, with its end cut at a whole character.
private func cut(_ text: String, bytes: Int) -> String {
    guard text.utf8.count > bytes else { return text }
    var kept = "", room = bytes - "…".utf8.count
    for character in text {
        room -= character.utf8.count
        if room < 0 { break }
        kept.append(character)
    }
    return kept + "…"
}
