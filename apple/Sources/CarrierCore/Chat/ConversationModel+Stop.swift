import Foundation

extension ConversationModel {
    public func stopTask(_ taskId: String) async {
        do {
            try await owner().stopTask(sessionId, task: taskId)
            clearRefusal()
            await poll()
        } catch {
            refusedText = nil
            refusal = report(error, "stop the task")
        }
    }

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

    public func escapeTurn() async {
        guard busy, takesMessages, holds.stopping == false, pendingApprovals(rows).isEmpty else { return }
        holds.stopping = true
        defer { holds.stopping = false }
        let writing = streaming.isEmpty == false
        let settled = events.last { $0.kind == "turn_end" }?.id ?? 0
        await stopTurn()
        guard refusal == nil, writing == false else { return }
        await poll()
        while polling { try? await Task.sleep(for: .milliseconds(20)) }
        giveBackUnanswered(after: settled)
    }

    private func giveBackUnanswered(after settled: Int) {
        guard draft.isEmpty, files.isEmpty, quote == nil,
            let at = events.lastIndex(where: { $0.kind == "user" }), events[at].id > settled, events[at].from == nil, let text = events[at].text
        else { return }
        let after = events[(at + 1)...]
        guard after.contains(where: { $0.kind == "turn_end" && $0.outcome == "interrupted" }),
            after.contains(where: { ["assistant", "tool_start", "approval"].contains($0.kind) }) == false
        else { return }
        let sent = splitAttachments(text)
        let carrier = carrierFolder(environment: ProcessInfo.processInfo.environment, home: NSHomeDirectory())
        files = sent.paths.map { sentFile(at: $0, host: key.host, carrierFolder: carrier) }
        picked += (events[at].references ?? []).filter { picked.contains($0) == false }
        putBack(sent.text)
    }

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
