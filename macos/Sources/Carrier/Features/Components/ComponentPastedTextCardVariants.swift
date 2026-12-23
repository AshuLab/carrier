#if !CARRIER_RELEASE
import CarrierCore
import CarrierUI
import SwiftUI

struct ComponentPastedTextCardVariants: View {
    @State private var open = true

    var body: some View {
        ComponentSection("1 · sent") {
            ComponentSample("closed") { PastedTextCard(text: text) }
            ComponentSample("open:") { PastedTextCard(text: text, open: $open) }
        }
    }

    private var text: String { Array(repeating: sample(.value), count: 40).joined(separator: "\n") }
}
#endif
