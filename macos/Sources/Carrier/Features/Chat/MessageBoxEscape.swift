import CarrierCore

extension MessageBox {
    func escape(_ open: SuggestionWord?) -> Bool {
        let step = escapeStep(
            dictating: dictation.session.owner == dictationOwner && dictation.session.state != .idle,
            listOpen: open != nil, walking: walk.walking, queued: queued, approval: approval, turnRunning: turn.running
        )
        switch step {
        case .endDictation: _ = dictation.cancel(ownedBy: dictationOwner)
        case .closeList: closedWord = open
        case .leaveWalk: if let draft = walk.cancel() { leaveWalk(with: draft) }
        case .takeBackQueued: takeBackQueued()
        case .minimizeApproval: minimizeApproval()
        case .stopTurn: stopTurn()
        case nil: return false
        }
        return true
    }
}
