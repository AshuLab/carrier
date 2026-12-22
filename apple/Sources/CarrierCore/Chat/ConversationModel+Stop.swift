import Foundation

extension ConversationModel {
    /// Stops one of the tasks the agent waits for in the background; the host refuses one that has already ended.
    public func stopTask(_ taskId: String) async {
        do {
            try await owner().stopTask(sessionId, task: taskId)
            clearRefusal()
            // like the other actions: the row reads as stopped now, not when the host's push or the next round gets here
            await poll()
        } catch {
            refusedText = nil
            refusal = report(error, "stop the task")
        }
    }

    /// The Stop all of the Subagents list: each subagent that runs in the view, through `stopTask`, as the header's Stop does one; a refusal means it ended meanwhile.
    public func stopSubagents() async {
        for task in subagents.running.compactMap(\.taskId) {
            do {
                try await owner().stopTask(sessionId, task: task)
            } catch {
                _ = report(error, "stop the subagent")
            }
        }
        await poll()
    }

    /// The Stop of the processes card's line: each process through `stopTask`, one at a time, and never `interrupt`, which with no turn running would stop
    /// the agent work as well. A refusal is said by `stopTask`, and the first one stays up when a later process stops cleanly; the rest are still asked.
    public func stopProcesses() async {
        var first: Refusal?
        for process in processesCard?.running ?? [] {
            await stopTask(process.id)
            first = first ?? refusal
        }
        if let first {
            refusedText = nil
            refusal = first
        }
    }

    /// The Stop button: ends the turn (with none running, the host stops what the agent waits for in the background), then stops each subagent
    /// still running (a refusal means it ended meanwhile); the queued message, if any, goes when the poll
    /// sees the agent idle.
    public func stop() async {
        await interrupted { try await $0.interrupt(sessionId) }
        for task in runningTasks(in: events) {
            do {
                try await owner().stopTask(sessionId, task: task)
            } catch {
                _ = report(error, "stop the subagent")
            }
        }
    }

    /// Interrupt on send and Send now: ends the turn and leaves agent work and background processes running.
    func stopTurn() async {
        await interrupted { try await $0.interruptTurn(sessionId) }
    }

    private func interrupted(_ ask: (SessionsHost) async throws -> Void) async {
        do {
            try await ask(owner())
            clearRefusal()
        } catch {
            refusedText = nil
            refusal = report(error, "stop the turn")
        }
    }
}

