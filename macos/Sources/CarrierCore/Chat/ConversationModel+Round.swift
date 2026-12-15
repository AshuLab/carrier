import Foundation
import Observation

extension ConversationModel {
    func round() async {
        // a round can be asked for from an action while another ends, so each interval has its own id
        let signpost = Signposts.poll.beginInterval("conversation poll", id: Signposts.poll.makeSignpostID())
        let eventsBefore = events.count
        var changed = answered == false
        defer { Signposts.poll.endInterval("conversation poll", signpost, "\(self.events.count - eventsBefore) new events, changed \(changed)") }
        let sendsBefore = sends
        if opened == false {
            opened = true
            await openFromCache()
        }
        do {
            var reply: ChatEvents
            var fresh: [ChatEvent]
            repeat {
                let request = Signposts.poll.beginInterval("events request", id: Signposts.poll.makeSignpostID())
                let tail = events.isEmpty
                do {
                    reply = try await readPage()
                    Signposts.poll.endInterval("events request", request, "\(reply.events.count) events")
                } catch {
                    Signposts.poll.endInterval("events request", request, "failed")
                    throw error
                }
                // ids only grow (the host reads after the cursor, in order): one already here is never added twice
                fresh = reply.events.filter { $0.id > (events.last?.id ?? 0) }
                // kept as each page comes, so a later page that fails does not lose the cursor's progress
                events += fresh
                await keep(fresh, from: reply, tail: tail)
                if let last = fresh.last(where: { $0.kind == "user" }) { lastUserText = last.text }
                cursor = max(cursor, reply.cursor)
                changed = changed || fresh.isEmpty == false
            // a full page that brought nothing new does not move the cursor: asking again would only get the same page
            } while reply.events.count >= Self.page && fresh.isEmpty == false
            let first = answered == false
            if switchTargetsAsked == false {
                switchTargetsAsked = true
                if let agents = try? await owner().agents() { switchTargets = agentChoices(agents) }
                changed = true
            }
            if let facts = reply.facts {
                // the summary of the reply says it, and the session answered: no list is asked
                if let named = facts.agent { agent = named }
                // as the lists said it: a session in the archive is not live and waits for nothing, though the host's `events` say what it has
                // (a session closed, archived and resumed is archived and live)
                live = facts.live && !facts.archived
                archived = facts.archived
                // `events` also answers for a child session, which the list leaves out and so never read as unknown; the app opens no child
                // (every id it has comes from that list), so `known` is always true here
                known = true
                preparingSession = reply.state == .preparing
                background = facts.archived ? [] : facts.background
                baseFolder = facts.baseFolder
                if folder != facts.folder { folder = facts.folder }
            } else {
                try await readSessionFromLists()
            }
            // only an idle session that is not being prepared (a plan that clones has no folder yet) can have lost its folder; and only a session of This Mac:
            // the path of another host's session is on that host's disk, which this Mac cannot see (that host refuses a send into a folder it lost)
            let gone = key.host == ServerChoice.thisMacID
                ? baseFolder.map { reply.state == .idle && reply.preparation == nil && archived == false && folderExists($0) == false } ?? false : false
            if folderGone != gone { folderGone = gone }
            settleAsleep(first: first)
            changed = changed || reply.streaming != streaming
            streaming = reply.streaming
            changed = changed || reply.pending != pending
            pending = reply.pending
            if preparation != reply.preparation { preparation = reply.preparation }
            restoring = reply.preparation == .running && reply.state != .preparing
            progress = reply.progress
            loaded = true
            answered = true
            failure = nil
            failures = 0
            options = reply.options
            commands = reply.commands
            if agent.isEmpty == false, agent != savedAgent {
                memory.saveAgent(key, agent)
                savedAgent = agent
            }
            if reply.commands.isEmpty == false, reply.commands != rememberedCommands {
                rememberedCommands = reply.commands
                memory.saveCommands(key, reply.commands)
            }
            if reply.options.isEmpty == false, reply.options != remembered {
                remembered = reply.options
                memory.save(key, reply.options)
            }
            if sends == sendsBefore, let state = reply.state {
                // the feed shows a subagent that never ended as stopped only while the session is not working; a turn is open (or waits for the person
                // or for its preparation) when the host says `turn`, else whenever the session is not idle
                let sessionWorking = state != .idle
                let turn = state == .waitingApproval || state == .preparing || (reply.turn ?? sessionWorking)
                changed = changed || busy != turn || working != sessionWorking
                busy = turn
                working = sessionWorking
            }
        } catch {
            let message = Self.words(error)
            if failure != message { log("session \(sessionId): \(message)") }
            failure = message
            failures += 1
        }
        // what the round makes of the events besides the feed, which has its own interval: the steps, the fork points, the subagents, the times
        let deriving = Signposts.feed.beginInterval("round derive", id: Signposts.feed.makeSignpostID())
        let preparing = preparationSteps(events, preparation: preparation, progress: progress, restoring: restoring)
        if preparing != steps { steps = preparing }
        if changed {
            remake()
            if followsOutput && atEnd { scrolls += 1 }
        }
        Signposts.feed.endInterval("round derive", deriving, "\(self.events.count) events")
        // a round that ends after its view went away (its task is cancelled) leaves the held message to the model of the session's next view,
        // which loaded it from `memory`: both would send it
        if busy == false, Task.isCancelled == false, let next = queued {
            queued = nil
            await deliver(next)
        }
    }

    /// Everything made of the events: the feed and what the lists beside it read.
    func remake() {
        let next = feed()
        if quotaErrorAppeared(from: rows, to: next) { onQuotaError?() }
        rows = next
        openSubagent = openCall.flatMap(work)
        forkPoints = CarrierCore.forkPoints(in: events)
        ended = endedProcesses(in: events)
        subagentTasks = Set(events.compactMap { $0.kind == "task" ? $0.taskId : nil })
        rebuildSubagents()
        // a stopped turn's cut is the second row of its `turn_end`
        times = Dictionary(events.compactMap { event -> (String, Int)? in
            switch event.kind {
            case "user", "assistant", "error", "compact", "notice": ("e\(event.id)", event.at)
            case "turn_end": (event.outcome == "interrupted" ? "e\(event.id)-stopped" : "e\(event.id)", event.at)
            default: nil
            }
        }) { $1 }
        mentions = rowMentions(events)
    }
}
