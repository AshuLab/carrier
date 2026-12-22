public enum EscapeStep: Equatable, Sendable {
    case endDictation, closeList, leaveWalk, takeBackQueued, minimizeApproval, stopTurn
}

public enum ApprovalShown: Sendable {
    case open, minimized
}

public func escapeStep(dictating: Bool, listOpen: Bool, walking: Bool, queued: Bool, approval: ApprovalShown?, turnRunning: Bool) -> EscapeStep? {
    if dictating { return .endDictation }
    if listOpen { return .closeList }
    if walking { return .leaveWalk }
    if queued { return .takeBackQueued }
    if let approval { return approval == .open ? .minimizeApproval : nil }
    return turnRunning ? .stopTurn : nil
}
