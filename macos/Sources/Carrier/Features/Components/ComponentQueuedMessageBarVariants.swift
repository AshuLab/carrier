#if !CARRIER_RELEASE
import CarrierCore
import CarrierUI
import SwiftUI

struct ComponentQueuedMessageBarVariants: View {
    var body: some View {
        ComponentSection("1 · one line over the message box") {
            ComponentSample("a short message") { bar(sample(.value)) }
            ComponentSample("a long message is cut") { bar(sample(.longDetail) + " " + sample(.longDetail)) }
            ComponentSample("a /command — Send now hidden") { bar("/compact", canSendNow: false) }
        }
    }

    private func bar(_ text: String, canSendNow: Bool = true) -> some View {
        QueuedMessageBar(text: text, edit: {}, sendNow: canSendNow ? {} : nil, remove: {}).padding(Tokens.Space.s10)
    }
}
#endif
