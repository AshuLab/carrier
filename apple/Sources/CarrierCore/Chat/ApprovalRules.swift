import Foundation

public let approvalIgnoresPressesAfterShown: TimeInterval = 0.6

extension ApprovalAnswer {
    public mutating func show(now: Date = Date()) { shownAt = now }

    public mutating func takesPress(repeated: Bool, now: Date = Date()) -> Bool {
        if repeated { return false }
        if minimized {
            minimized = false
            show(now: now)
            return false
        }
        guard let shownAt else { return false }
        return (0..<approvalIgnoresPressesAfterShown).contains(now.timeIntervalSince(shownAt)) == false
    }
}

extension ApprovalCard {
    public var allowChoice: String { choices.first(where: \.allow)?.id ?? "allow" }
    public var declineChoice: String { choices.first { $0.allow == false }?.id ?? "deny" }

    public func step(of draft: ApprovalAnswer) -> Int { max(0, min(draft.step, questions.count - 1)) }

    public func answerText(_ draft: ApprovalAnswer, question at: Int) -> String {
        guard questions.indices.contains(at) else { return "" }
        let options = questions[at].options
        let picked = draft.picked[at] ?? []
        var parts = picked.filter { $0 < options.count }.sorted().map { options[$0].label }
        let own = draft[own: at].trimmingCharacters(in: .whitespacesAndNewlines)
        if picked.contains(options.count), own.isEmpty == false { parts.append(own) }
        return parts.joined(separator: ", ")
    }

    public func isComplete(_ draft: ApprovalAnswer) -> Bool { answerText(draft, question: step(of: draft)).isEmpty == false }

    public func pickedOther(_ draft: ApprovalAnswer) -> Bool {
        let at = step(of: draft)
        return questions.indices.contains(at) && (draft.picked[at] ?? []).contains(questions[at].options.count)
    }

    public func needsForward(_ draft: ApprovalAnswer) -> Bool {
        let at = step(of: draft)
        return questions.indices.contains(at) && (questions[at].multiSelect || at == questions.count - 1 || pickedOther(draft))
    }

    public func pick(_ option: Int, in draft: inout ApprovalAnswer) {
        let at = step(of: draft)
        guard questions.indices.contains(at) else { return }
        if questions[at].multiSelect {
            draft.picked[at, default: []].formSymmetricDifference([option])
        } else {
            draft.picked[at] = [option]
            if needsForward(draft) == false { draft.step = at + 1 }
        }
    }

    public func forward(_ draft: inout ApprovalAnswer) -> [String: String]? {
        guard isComplete(draft) else { return nil }
        let at = step(of: draft)
        if at < questions.count - 1 {
            draft.step = at + 1
            return nil
        }
        return Dictionary(questions.indices.map { (questions[$0].question, answerText(draft, question: $0)) }) { _, last in last }
    }

    public func back(_ draft: inout ApprovalAnswer) { draft.step = max(0, step(of: draft) - 1) }
}
