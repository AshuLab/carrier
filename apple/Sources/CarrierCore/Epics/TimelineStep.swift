// What the epic timeline is made of; `EpicTimeline.swift` builds it.

public struct TimelineStep: Equatable, Identifiable {
    public enum Kind: Equatable {
        case queued, triage, refine, build, final, ready, merged, cancelled
        case review(Int)
    }

    public enum State: Equatable {
        case done, current, toCome, ready, cancelled, queued
        /// Stopped on its quota, and goes on by itself.
        case waiting
        /// It was running when Fleet was stopped.
        case halfway
        case stopped(Attention)
    }

    public var id: Int
    public var kind: Kind
    public var state: State
    public var title: String
    /// Grey beside the title of the current step.
    public var detail: String?
    /// The one-line summary of a done step, what has to happen to reach one to come, or the paragraph of a queued or ready one.
    public var line: String?
    public var time: String?
    /// The engine's words for an answer it saved and has not restarted the epic on; only the current step has it.
    public var note: String?
    /// The ones working first, then the newest.
    public var agents: [TimelineAgent] = []
    /// What the person answered in this step, oldest first.
    public var answers: [TimelineAnswer] = []

    public enum Row: Equatable, Identifiable {
        case agent(TimelineAgent)
        case you(TimelineAnswer)

        public var id: String {
            switch self {
            case .agent(let agent): agent.id
            case .you(let answer): "you \(answer.at)"
            }
        }
    }

    /// The agents with the answers between them: each above the agent that asked.
    public var rows: [Row] {
        var rows: [Row] = []
        for agent in agents {
            rows += answers.reversed().filter { $0.above == agent.id }.map(Row.you)
            rows.append(.agent(agent))
        }
        return rows + answers.reversed().filter { answer in agents.contains { $0.id == answer.above } == false }.map(Row.you)
    }

    /// What a folded step says aloud: it, what it left, who worked on it and how long.
    public var spoken: String {
        var who: [String] = []
        for agent in agents.reversed() {
            let one = "\(agent.role) (\(agentName(agent.harness)))"
            if who.contains(one) == false { who.append(one) }
        }
        return ([title, line] + who + [time]).compactMap { $0 }.joined(separator: ", ")
    }

    /// The tools that worked in the step, each once, in the order they came.
    public var harnesses: [String] {
        var found: [String] = []
        for agent in agents.reversed() where found.contains(agent.harness) == false { found.append(agent.harness) }
        return found
    }
}

public struct TimelineAnswer: Equatable {
    public var at: Int
    public var text: String?
    public var option: String?
    public var files: [String]
    /// The side taken in a disagreement, in words.
    public var side: String?
    /// The execution id of the agent that asked.
    public var above: String?
}

public struct TimelineAgent: Equatable, Identifiable {
    public enum Tone: Equatable { case good, warning, bad, neutral }

    public struct Badge: Equatable {
        public var text: String
        public var tone: Tone
    }

    /// What a working agent did last; `chip` is nil for words that are not a call.
    public struct Action: Equatable {
        public var chip: KindChip?
        public var text: String
        public var ms: Int
    }

    /// The execution id.
    public var id: String
    public var role: String
    public var harness: String
    /// The account it runs on; nil for the tool's default one.
    public var account: String?
    public var model: String?
    public var effort: String?
    /// The GitHub identity it acted as.
    public var identity: String?
    public var says: String?
    public var badge: Badge?
    /// How long it ran; nil while it runs.
    public var time: String?
    public var working: Bool
    public var action: Action?
    public var attempt: String?
}
