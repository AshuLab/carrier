import CarrierCore
import CarrierUI
import SwiftUI

/// The iPhone's message box of the new session (the chat's is `ChatMessageBox`): a field that grows with what is written (up to eight lines, then it scrolls), the chips of what runs the message (`chips`: where it works, which agent) and
/// the round send button at the right (a spinner while the message is on its way). It is the layer of controls, so it is glass; it sits at the foot of its screen, over the keyboard when it is up.
/// The words it says and what the chips open are the caller's: the box owns the field and the button.
struct PhoneMessageBox<Chips: View>: View {
    @Binding var text: String
    let placeholder: String
    /// The message can be sent now (words, a place, an agent); the button is off otherwise.
    let canSend: Bool
    /// The message is on its way: the button turns, and a second tap does nothing.
    var sending = false
    /// The field takes the keyboard when the box appears.
    var autofocus = false
    let send: () -> Void
    @ViewBuilder let chips: Chips
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s2) {
            TextField(placeholder, text: $text, axis: .vertical)
                .lineLimit(1...8)
                .scaledFont(17)
                .focused($focused)
                .padding(.horizontal, Tokens.Space.s6).padding(.top, Tokens.Space.s6)
                .accessibilityLabel(placeholder)
            HStack(spacing: Tokens.Space.s6) {
                chips
                Spacer(minLength: Tokens.Space.s4)
                SendButton(written: canSend, canSend: canSend, sending: sending, send: send)
            }
        }
        .composerSurface(padding: EdgeInsets(top: Tokens.Space.s8, leading: Tokens.Space.s10, bottom: Tokens.Space.s6, trailing: Tokens.Space.s10))
        .padding(.horizontal, Tokens.Space.s12).padding(.bottom, Tokens.Space.s6)
        .onAppear { if autofocus { focused = true } }
    }
}

    }
}
