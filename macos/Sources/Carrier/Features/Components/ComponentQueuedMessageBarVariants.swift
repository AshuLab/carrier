#if !CARRIER_RELEASE
import CarrierCore
import CarrierUI
import SwiftUI

struct ComponentQueuedMessageBarVariants: View {
    var body: some View {
        ComponentSection("1 · one line over the message box") {
            ComponentSample("sendNow: set — sending does not stop the turn") { bar(sample(.value), sendNow: {}) }
            ComponentSample("sendNow: nil — the setting already stops it") { bar(sample(.value), sendNow: nil) }
            ComponentSample("a long message is cut") { bar(sample(.longDetail) + " " + sample(.longDetail), sendNow: {}) }
        }
    }

    private func bar(_ text: String, sendNow: (() -> Void)?) -> some View {
        QueuedMessageBar(text: text, edit: {}, sendNow: sendNow, remove: {}).padding(Tokens.Space.s10)
    }
}
#endif
