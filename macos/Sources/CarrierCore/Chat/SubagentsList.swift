import Foundation

/// How many of the things a view launched run now and how many ended: what a segment of the header's capsule draws. The segment is there while either is
/// more than none, so one that ended stays to be read until it is cleared.
public struct BackgroundCounts: Equatable, Sendable {
    public let running: Int
    public let finished: Int
    /// Of the finished, how many failed.
    public let failed: Int

    public init(running: Int, finished: Int, failed: Int = 0) {
        (self.running, self.finished, self.failed) = (running, finished, failed)
    }

    public var isVisible: Bool { running + finished > 0 }
    public var isRunning: Bool { running > 0 }
    /// The red mark beside the numbers: only while nothing runs and one failed.
    public var showsFailure: Bool { running == 0 && failed > 0 }

    /// What VoiceOver and the tooltip say of the segment: "Subagents, 2 running, 3 finished" (and "1 failed" when the mark shows).
    func spoken(_ words: (Int, Int) -> String, bundle: Bundle?, locale: Locale) -> String {
        let counts = words(running, finished)
        return showsFailure ? "\(counts), \(Copy.chatCountsFailedSpoken(failed: failed, bundle: bundle, locale: locale))" : counts
    }
}

/// The subagents one view launched, in the order they started: the main agent's for the conversation, a subagent's for its own view. A subagent launched by
/// another is in the list of the one that launched it only; opening it shows its own.
public struct SubagentsList: Equatable {
    public static let empty = SubagentsList(subagents: [])

    public private(set) var subagents: [Subagent]

    public init(subagents: [Subagent]) {
        self.subagents = subagents
    }

    public var running: [Subagent] { subagents.filter { $0.status == .running } }
    /// The ones that ended, the last to end first.
    public var finished: [Subagent] {
        subagents.enumerated().filter { $0.element.status != .running }.sorted {
            let e0 = $0.element.endedAt ?? $0.element.startedAt
            let e1 = $1.element.endedAt ?? $1.element.startedAt
            return e0 != e1 ? e0 > e1 : $0.offset > $1.offset
        }.map(\.element)
    }

    public var counts: BackgroundCounts {
        let ended = subagents.filter { $0.status != .running }
        return BackgroundCounts(running: subagents.count - ended.count, finished: ended.count, failed: ended.filter { $0.status == .failed }.count)
    }

    /// The same list without the finished ones whose ids are in `cleared` (Clear hides them for this open conversation); a running one stays.
    public func hiding(_ cleared: Set<String>) -> SubagentsList {
        var list = self
        list.subagents.removeAll { $0.status != .running && cleared.contains($0.id) }
        return list
    }

    /// What VoiceOver and the tooltip say for the Subagents button.
    public func buttonSpoken(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        counts.spoken({ Copy.chatSubagentsCountsSpoken(running: $0, finished: $1, bundle: bundle, locale: locale) }, bundle: bundle, locale: locale)
    }
}

/// The subagents `scope` launched, from the events of a session: `nil` is the main agent, else the `taskId` of the subagent whose view is open. A subagent is
/// the main agent's when its call is one of the main agent's, and a subagent's when its launching call (`parentCallId`) is that subagent's; one whose launcher
/// the events do not show is the main agent's.
public func subagentsList(in events: [ChatEvent], working: Bool = true, scope: String? = nil, bundle: Bundle? = nil, locale: Locale = .current) -> SubagentsList {
    subagentsList(launched: launchedSubagents(in: events, rows: chatFeed(events, working: working, bundle: bundle, locale: locale), working: working, bundle: bundle, locale: locale), scope: scope)
}

/// A subagent and the call that launched it when another subagent did (`parentCallId`); nil for the main agent's.
typealias Launched = (parent: String?, subagent: Subagent)

/// Every subagent the events show, from the `rows` they make: the main agent's are in the rows, the nested ones are made from the events.
func launchedSubagents(in events: [ChatEvent], rows: [FeedRow], working: Bool, bundle: Bundle? = nil, locale: Locale = .current) -> [Launched] {
    // Nested subagents (`parentCallId != nil`) are not placed in `ToolGroup.subagents` by `chatFeed`, so collect them here.
    var nested: [String: (parent: String, subagent: Subagent)] = [:]
    for event in events {
        if event.kind == "task" {
            let call = event.callId ?? "e\(event.id)"
            if let parent = event.parentCallId {
                if nested[call] != nil {
                    nested[call]?.subagent.apply(task: event)
                } else {
                    nested[call] = (parent, Subagent(task: event, bundle: bundle, locale: locale))
                }
            } else if nested[call] != nil {
                nested[call]?.subagent.apply(task: event)
            }
        } else if let parent = event.parentCallId, nested[parent] != nil {
            nested[parent]?.subagent.apply(inside: event)
        }
    }
    if working == false, let last = events.last?.at {
        for call in nested.keys where nested[call]?.subagent.status == .running {
            nested[call]?.subagent.stop(at: last)
        }
    }

    var launched: [Launched] = []
    for row in rows {
        guard case .tools(_, let group) = row else { continue }
        launched += group.subagents.map { (nil, $0) }
    }
    launched += nested.values.map { ($0.parent, $0.subagent) }
    return launched
}

/// The subagents `scope` launched among all of them.
func subagentsList(launched: [Launched], scope: String?) -> SubagentsList {
    let launchers = Dictionary(launched.map { ($0.subagent.id, $0.subagent) }) { first, _ in first }
    let owned = launched.enumerated().filter { $0.element.parent.flatMap { launchers[$0]?.taskId } == scope }.sorted {
        let s0 = $0.element.subagent.startedAt
        let s1 = $1.element.subagent.startedAt
        return s0 != s1 ? s0 < s1 : $0.offset < $1.offset
    }
    return SubagentsList(subagents: owned.map(\.element.subagent))
}
