#if !CARRIER_RELEASE
import CarrierCore
import CarrierUI
import SwiftUI

struct ComponentQueuedMessageBarVariants: View {
    var body: some View {
        ComponentSection("1 · one line over the message box") {
            ComponentSample("a short message") { bar(sample(.value)) }
            ComponentSample("a long message is cut") { bar(sample(.longDetail) + " " + sample(.longDetail)) }
        }
    }

    private func bar(_ text: String) -> some View {
        QueuedMessageBar(text: text, edit: {}, sendNow: {}, remove: {}).padding(Tokens.Space.s10)
    }
}
#endif
