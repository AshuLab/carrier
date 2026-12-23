#if !CARRIER_RELEASE
import CarrierCore
import CarrierUI
import SwiftUI

struct ComponentSendButtonVariants: View {
    @State private var written = false

    var body: some View {
        ComponentSection("1 · what a press will do") {
            ComponentSample("written: false, idle — Send, off") { button(written: false) }
            ComponentSample("written: true, idle — Send") { button(written: true) }
            ComponentSample("written: false, running — Stop") { button(SendTurn(running: true), written: false) }
            ComponentSample("whileWorking: .steer — Steer") { button(SendTurn(running: true, whileWorking: .steer), written: true) }
            ComponentSample("whileWorking: .queue — Queue") { button(SendTurn(running: true, whileWorking: .queue), written: true) }
            ComponentSample("whileWorking: .interrupt — Interrupt") { button(SendTurn(running: true, whileWorking: .interrupt), written: true) }
        }
        ComponentSection("2 · the word grows out of the circle") {
            ComponentSample("running, switch written on and off") {
                HStack {
                    Toggle(sample(.value), isOn: $written).toggleStyle(.switch)
                    Spacer()
                    button(SendTurn(running: true), written: written)
                }
            }
        }
    }

    private func button(_ turn: SendTurn = SendTurn(), written: Bool) -> some View {
        SendButton(turn: turn, written: written, canSend: written, send: {}).padding(Tokens.Space.s10)
    }
}
#endif
