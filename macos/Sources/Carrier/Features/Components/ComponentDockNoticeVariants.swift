#if !CARRIER_RELEASE
import CarrierCore
import CarrierUI
import SwiftUI

struct ComponentDockNoticeVariants: View {
    var body: some View {
        ComponentSection("1 · a notice over the message box") {
            ComponentSample(".neutral, icon: — how the session stands") { DockNotice(icon: .sleep, title: sample(.value), line: sample(.longDetail)).padding(Tokens.Space.s10) }
            ComponentSample(".warning — what the person can solve") { DockNotice(.warning, title: sample(.value), line: sample(.value)).padding(Tokens.Space.s10) }
            ComponentSample(".error, action: — what failed, with its way out") {
                DockNotice(.error, title: sample(.value), line: sample(.longDetail), action: (Copy.pieceTryAgain(), {})).padding(Tokens.Space.s10)
            }
            ComponentSample("line: nil, dismiss: — one line the person closes") { DockNotice(.warning, title: sample(.value), line: nil, dismiss: {}).padding(Tokens.Space.s10) }
        }
    }
}
#endif
