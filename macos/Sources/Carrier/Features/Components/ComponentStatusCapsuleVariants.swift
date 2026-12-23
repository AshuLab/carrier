#if !CARRIER_RELEASE
import CarrierCore
import CarrierUI
import SwiftUI

struct ComponentStatusCapsuleVariants: View {
    var body: some View {
        ComponentSection("1 · how a screen stands") {
            ComponentSample("busy: — working by itself") { StatusCapsule(sample(.value), busy: true).padding(Tokens.Space.s10) }
            ComponentSample("words alone") { StatusCapsule(sample(.value)).padding(Tokens.Space.s10) }
            ComponentSample("warning:action: — the person has to act") { StatusCapsule(sample(.value), warning: true) {}.padding(Tokens.Space.s10) }
        }
    }
}
#endif
