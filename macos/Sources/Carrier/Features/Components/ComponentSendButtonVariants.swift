#if !CARRIER_RELEASE
import CarrierCore
import CarrierUI
import SwiftUI

struct ComponentSendButtonVariants: View {
    @State private var written = false
    @State private var whileWorking: WhileWorking = .steer

    var body: some View {
        ComponentSection("1 · what a press will do") {
            ComponentSample("written: false, idle — Send, off") { button(written: false) }
            ComponentSample("written: true, idle — Send") { button(written: true) }
            ComponentSample("written: false, running — Stop") { button(SendTurn(running: true), written: false) }
            ComponentSample("whileWorking: .steer — Steer (accent glass, divert arrow)") { button(SendTurn(running: true, whileWorking: .steer), written: true) }
            ComponentSample("whileWorking: .queue — Queue (neutral glass)") { button(SendTurn(running: true, whileWorking: .queue), written: true) }
            ComponentSample("whileWorking: .interrupt — Interrupt (orange)") { button(SendTurn(running: true, whileWorking: .interrupt), written: true) }
            ComponentSample("whileWorking: .steer, command: true — falls back to Queue") { button(SendTurn(running: true, whileWorking: .steer, command: true), written: true) }
        }
        ComponentSection("2 · the word grows out of the circle") {
            ComponentSample("running, switch written on and off and try each mode") {
                HStack {
                    Toggle(sample(.value), isOn: $written).toggleStyle(.switch)
                    SegmentedChoice(
                        options: [
                            (WhileWorking.steer, Copy.chatSteer(), nil),
                            (.queue, Copy.chatQueue(), nil),
                            (.interrupt, Copy.chatInterrupt(), nil),
                        ],
                        selection: $whileWorking
                    )
                    Spacer()
                    button(SendTurn(running: true, whileWorking: whileWorking), written: written)
                }
            }
        }
    }

    private func button(_ turn: SendTurn = SendTurn(), written: Bool) -> some View {
        SendButton(turn: turn, written: written, canSend: written, send: {}).padding(Tokens.Space.s10)
    }
}
#endif
