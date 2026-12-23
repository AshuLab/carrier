#if !CARRIER_RELEASE
import CarrierCore
import CarrierUI
import SwiftUI

struct ComponentApprovalCardVariants: View {
    var body: some View {
        ComponentSection("1 · permission — one more waits behind") { Demo(card: .fixture("permission"), behind: 1) }
        ComponentSection("2 · plan — only the middle scrolls") { Demo(card: .fixture("plan")) }
        ComponentSection("3 · questions — one pick with a preview, then several") { Demo(card: .fixture("question"), behind: 1) }
        ComponentSection("4 · answer on its way — takes no second one") { Demo(card: .fixture("permission"), answering: true) }
        ComponentSection("5 · minimized — offers no answer") {
            Demo(card: .fixture("permission"), behind: 1, minimized: true)
            Demo(card: .fixture("question"), minimized: true)
        }
        ComponentSection("6 · answered") {
            ApprovalDecidedView(text: sample(.value), allow: true)
            ApprovalDecidedView(text: sample(.value), allow: false)
        }
    }

    private struct Demo: View {
        let card: ApprovalCard?
        var behind: Int
        var answering: Bool
        @State private var draft: ApprovalAnswer

        init(card: ApprovalCard?, behind: Int = 0, answering: Bool = false, minimized: Bool = false) {
            (self.card, self.behind, self.answering) = (card, behind, answering)
            _draft = State(initialValue: ApprovalAnswer(minimized: minimized))
        }

        var body: some View {
            if let card {
                ApprovalCardView(card: card, behind: behind, draft: $draft, answering: answering, takesCommandReturn: true, answer: { _, _, _ in
                    draft = ApprovalAnswer()
                    draft.show()
                }) {
                    CodeBlockView(language: card.tool, code: $0)
                }
                .environment(\.alertSurface, .glass)
            }
        }
    }
}
#endif
