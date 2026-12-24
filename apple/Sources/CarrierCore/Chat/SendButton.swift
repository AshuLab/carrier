import Foundation

public enum SendButtonAction: Equatable, Sendable, CaseIterable {
    case send, steer, queue, interrupt, stop
}

public struct SendTurn: Equatable, Sendable {
    public var running: Bool
    public var agentWork: Bool
    public var approval: Bool
    public var whileWorking: WhileWorking
    public var canSteer: Bool
    public var command: Bool

    public init(
        running: Bool = false, agentWork: Bool = false, approval: Bool = false,
        whileWorking: WhileWorking = .steer, canSteer: Bool = true, command: Bool = false
    ) {
        (self.running, self.agentWork, self.approval, self.whileWorking, self.canSteer, self.command) =
            (running, agentWork, approval, whileWorking, canSteer, command)
    }
}

public let stopIgnoresClicksAfterSend: TimeInterval = 0.6

public func sendButton(_ turn: SendTurn, written: Bool, sentAt: Date? = nil, now: Date = Date()) -> (action: SendButtonAction, takesClick: Bool) {
    let action: SendButtonAction =
        if written == false { turn.running || turn.agentWork ? .stop : .send }
        else if turn.approval { .queue }
        else if turn.running {
            switch turn.whileWorking {
            case .interrupt: .interrupt
            case .steer: turn.canSteer && turn.command == false ? .steer : .queue
            case .queue: .queue
            }
        }
        else { .send }
    let justSent = sentAt.map { now.timeIntervalSince($0) < stopIgnoresClicksAfterSend } ?? false
    return (action, action != .stop || justSent == false)
}

extension ConversationModel {
    public var showsStop: Bool { takesMessages && sendButton(sendTurn(whileWorking: .steer), written: false).action == .stop }

    public func sendTurn(whileWorking: WhileWorking) -> SendTurn {
        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        return SendTurn(
            running: busy && preparation != .failed, agentWork: background.contains { $0.agentWork },
            approval: pendingApprovals(rows).isEmpty == false, whileWorking: whileWorking,
            canSteer: canSteerTurn, command: invokedCommand(in: trimmed, among: shownCommands) != nil)
    }
}
