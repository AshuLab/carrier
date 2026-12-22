#if !CARRIER_RELEASE
import CarrierCore
import CarrierUI
import SwiftUI

struct ComponentSendButtonVariants: View {
    var body: some View {
        ComponentSection("1 · what a press will do") {
            ComponentSample("written: false, idle — Send, off") { button(written: false) }
            ComponentSample("written: true, idle — Send") { button(written: true) }
            ComponentSample("written: false, running — Stop") { button(SendTurn(running: true), written: false) }
            ComponentSample("written: true, running — Queue") { button(SendTurn(running: true), written: true) }
            ComponentSample("whileWorking: .interrupt — Interrupt") { button(SendTurn(running: true, whileWorking: .interrupt), written: true) }
        }
    }

    private func button(_ turn: SendTurn = SendTurn(), written: Bool) -> some View {
        SendButton(turn: turn, written: written, canSend: written, send: {}).padding(Tokens.Space.s10)
    }
}
#endif
