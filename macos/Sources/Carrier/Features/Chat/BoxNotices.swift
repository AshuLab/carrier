import CarrierCore
import CarrierUI
import SwiftUI

struct BoxNotices: View {
    let dictation: DictationController
    let owner: String
    @Binding var attachNotice: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var appears: AnyTransition { reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity) }

    var body: some View {
        if let failure = dictation.session.failure(for: owner) {
            DockNotice(.error, title: Copy.chatDictationFailed(), line: failure.cause, dismiss: { dictation.session.dismissFailure(for: owner) })
                .transition(appears)
        }
        if let attachNotice {
            let parts = splitNotice(attachNotice)
            DockNotice(.warning, title: parts.title, line: parts.detail, dismiss: { self.attachNotice = nil })
                .transition(appears)
        }
    }
}
