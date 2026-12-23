import Foundation

public enum SendButtonAction: Equatable, Sendable, CaseIterable {
    case send, queue, interrupt, stop
}

public struct SendTurn: Equatable, Sendable {
    public var running: Bool
    public var agentWork: Bool
    public var approval: Bool
    public var whileWorking: WhileWorking

    public init(running: Bool = false, agentWork: Bool = false, approval: Bool = false, whileWorking: WhileWorking = .queue) {
        (self.running, self.agentWork, self.approval, self.whileWorking) = (running, agentWork, approval, whileWorking)
    }
}

public let stopIgnoresClicksAfterSend: TimeInterval = 0.6

public func sendButton(_ turn: SendTurn, written: Bool, sentAt: Date? = nil, now: Date = Date()) -> (action: SendButtonAction, takesClick: Bool) {
    let action: SendButtonAction =
        if written == false { turn.running || turn.agentWork ? .stop : .send }
        else if turn.approval { .queue }
        else if turn.running { turn.whileWorking == .interrupt ? .interrupt : .queue }
        else { .send }
    let justSent = sentAt.map { now.timeIntervalSince($0) < stopIgnoresClicksAfterSend } ?? false
    return (action, action != .stop || justSent == false)
}

extension ConversationModel {
    public var showsStop: Bool { takesMessages && sendButton(sendTurn(whileWorking: .queue), written: false).action == .stop }

    public func sendTurn(whileWorking: WhileWorking) -> SendTurn {
        SendTurn(
            running: busy && preparation != .failed, agentWork: background.contains { $0.agentWork },
            approval: pendingApprovals(rows).isEmpty == false, whileWorking: whileWorking)
    }
}
