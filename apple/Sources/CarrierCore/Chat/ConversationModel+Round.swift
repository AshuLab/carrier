import Foundation
import Observation

extension ConversationModel {
    /// One round: reads pages until one is not full, then rebuilds the feed when something changed. A round asked for while one is under
    /// way (an action's, or the one `deliver` asks from inside a round) is not a second reader of the same cursor: the one under way goes
    /// round once more when it ends.
    public func poll() async {
        guard polling == false else {
            again = true
            return
        }
        polling = true
        defer { polling = false }
        repeat {
            again = false
            // a round goes on when its view leaves: the model may be kept for the next one, and a cut round would read there as a host that failed
            await Task { await round() }.value
            await deliverQueued()
        } while again
    }

    func round() async {
        // a round can be asked for from an action while another ends, so each interval has its own id
        let signpost = Signposts.poll.beginInterval("conversation poll", id: Signposts.poll.makeSignpostID())
        let eventsBefore = events.count
        var changed = answered == false
        var clearedWork: Int?
        defer { Signposts.poll.endInterval("conversation poll", signpost, "\(self.events.count - eventsBefore) new events, changed \(changed)") }
        let sendsBefore = sends
        if opened == false {
            opened = true
            await openFromCache()
        }
        do {
            var reply: ChatEvents
            var fresh: [ChatEvent]
            var tail: Bool
            repeat {
                let request = Signposts.poll.beginInterval("events request", id: Signposts.poll.makeSignpostID())
                do {
                    reply = try await readPage()
                    Signposts.poll.endInterval("events request", request, "\(reply.events.count) events")
                } catch {
                    Signposts.poll.endInterval("events request", request, "failed")
                    throw error
                }
                // asked after the page came: finding another database drops what was held, and the page is then the tail
                tail = events.isEmpty
                // ids only grow (the host reads after the cursor, in order): one already here is never added twice
                fresh = reply.events.filter { $0.id > (events.last?.id ?? 0) }
                // kept as each page comes, so a later page that fails does not lose the cursor's progress
                events += fresh
                await keep(fresh, from: reply, tail: tail)
                if let last = fresh.last(where: { $0.kind == "user" }) { lastUserText = last.text }
                assign(\.cursor, max(cursor, reply.cursor))
                changed = changed || fresh.isEmpty == false
            // a full page that brought nothing new does not move the cursor: asking again would only get the same page; the tail is the newest there is
            } while tail == false && reply.events.count >= Self.page && fresh.isEmpty == false
            let first = answered == false
            clearedWork = reply.facts?.clearedWork
            if let facts = reply.facts {
                // the summary of the reply says it, and the session answered: no list is asked
                if let named = facts.agent { assign(\.agent, named) }
                // as the lists said it: a session in the archive is not live and waits for nothing, though the host's `events` say what it has
                // (a session closed, archived and resumed is archived and live)
                assign(\.live, facts.live && !facts.archived)
                assign(\.archived, facts.archived)
                assign(\.parentId, facts.parentSessionId)
                assign(\.hostTitle, facts.title)
                // `events` also answers for a child session, which the list leaves out and so never read as unknown (a card of the parent opens it,
                // and the summary names the parent), so `known` is always true here
                known = true
                preparingSession = reply.state == .preparing
                assign(\.background, facts.archived ? [] : facts.background)
                baseFolder = facts.baseFolder
                assign(\.folder, facts.folder)
            } else {
                try await readSessionFromLists()
            }
            // only an idle session that is not being prepared (a plan that clones has no folder yet) can have lost its folder; and only a session of This Mac:
            // the path of another host's session is on that host's disk, which this Mac cannot see (that host refuses a send into a folder it lost)
            let gone = key.host == ServerChoice.thisMacID
                ? baseFolder.map { reply.state == .idle && reply.preparation == nil && archived == false && folderExists($0) == false } ?? false : false
            assign(\.folderGone, gone)
            settleAsleep(first: first)
            changed = changed || reply.streaming != streaming
            streaming = reply.streaming
            changed = changed || reply.pending != pending
            pending = reply.pending
            assign(\.answerDrafts, answerDrafts.filter { pending.contains($0.key) })
            assign(\.answeringApprovals, answeringApprovals.filter { pending.contains($0) })
            assign(\.preparation, reply.preparation)
            restoring = reply.preparation == .running && reply.state != .preparing
            progress = reply.progress
            assign(\.answered, true)
            assign(\.failure, nil)
            assign(\.unreachable, false)
            failures = 0
            assign(\.options, reply.options)
            assign(\.commands, reply.commands)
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
                assign(\.busy, turn)
                assign(\.working, sessionWorking)
            }
        } catch {
            // the host refuses a session it does not have: another device deleted it (`run` stops reading)
            if case ControlError.remote(let refusal) = error, refusal.has("session.unknown") { assign(\.gone, true) }
            let message = Self.words(error)
            if failure != message { log("session \(sessionId): \(message)") }
            assign(\.failure, message)
            assign(\.unreachable, isConnectionFailure(error))
            failures += 1
        }
        // what the round does on the main thread with the events: the steps, and what the feed pass made (`remake` waits for it off the main thread and `apply` is its own interval)
        remakeGroups()
        if changed { await remake() }
        if answered { assign(\.loaded, true) }
        await readEndedWork(clearedWork)
        if answered, switchTargetsAsked == false {
            switchTargetsAsked = true
            if let agents = try? await owner().agents() { assign(\.switchTargets, agentChoices(agents)) }
        }
        if let held = (try? owner().heldOffers)?.steers {
            assign(\.hostSteers, held)
        } else if answered, offersAsked == false {
            offersAsked = true
            if let offers = try? await owner().offers() { assign(\.hostSteers, offers.steers) }
        }
    }

    /// A round that ends after its view went away (its task is cancelled) leaves the held message to the session's next view, which may load it from `memory`: both would send it.
    func deliverQueued() async {
        if busy == false, waking == false, Task.isCancelled == false, let next = queued {
            queued = nil
            if folderGone { putBack(next) }
            await deliver(next)
        }
    }

    /// Waits until the next round is due; false when the task was cancelled.
    func rest() async -> Bool {
        let active = busy || working || streaming.isEmpty == false || preparation == .running
        let seconds = pushed && failures == 0 ? safety(viewing.state.canBeSeen) : conversationWait(state: viewing.state, turnRunning: active, failures: failures) ?? conversationPause
        do {
            if let sleep {
                try await sleep(.seconds(seconds))
            } else {
                // the nap waits on a task of its own, which does not hear a cancellation: cutting it short ends the wait with the task
                await withTaskCancellationHandler { await nap.sleep(seconds: seconds) } onCancel: { nap.wake() }
                try Task.checkCancellation()
            }
        } catch { return false }
        return true
    }
}
