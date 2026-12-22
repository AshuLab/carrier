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

