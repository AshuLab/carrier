import CarrierCore
import SwiftUI
import Testing
@testable import CarrierUI

@MainActor @Test func theMinimizedLineSaysTheCommandOrTheQuestionAndTheCount() throws {
    func value(_ fixture: String, behind: Int) throws -> String {
        let card = try #require(ApprovalCard.fixture(fixture))
        return ApprovalCardView(card: card, behind: behind, draft: .constant(ApprovalAnswer()), answering: false, takesCommandReturn: true, answer: { _, _, _ in }) { Text($0) }.lineValue
    }
    let permission = try #require(ApprovalCard.fixture("permission"))
    let command = try #require(permission.arg?.split(separator: "\n").first)
    #expect(try value("permission", behind: 2) == "\(command), \(Copy.chatApprovalMoreWaiting(count: 2))")
    let questions = try #require(ApprovalCard.fixture("question"))
    #expect(try value("question", behind: 0) == "\(questions.questions[0].question), \(Copy.chatQuestionCount(step: 1, total: questions.questions.count))")
}
