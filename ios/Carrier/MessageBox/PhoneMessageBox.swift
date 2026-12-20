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
                BoxSendButton(canSend: canSend, sending: sending, send: send, stop: {})
            }
        }
        .padding(.horizontal, Tokens.Space.s10).padding(.top, Tokens.Space.s8).padding(.bottom, Tokens.Space.s6)
        .glassSurface(.regular, flat: Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .padding(.horizontal, Tokens.Space.s12).padding(.bottom, Tokens.Space.s6)
        .onAppear { if autofocus { focused = true } }
    }
}

/// The round button at the right of a message box: send (grey while nothing can be sent), a spinner while the message is on its way, or stop while a turn is open (`running`) and nothing is written, drawn as an outline so it does not read as send.
struct BoxSendButton: View {
    let canSend: Bool
    var running = false
    var sending = false
    let send: () -> Void
    let stop: () -> Void

    var body: some View {
        if running, canSend == false {
            Button(action: stop) {
                Image(systemName: "square.fill").font(.system(size: 11)).foregroundStyle(Color.primary)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(Color(.systemBackground)))
                    .overlay(Circle().strokeBorder(Color.primary, lineWidth: 1.5))
                    .frame(width: 44, height: 44).contentShape(Circle())
            }
            .accessibilityLabel(Copy.phoneMessageStop())
        } else if sending {
            ProgressView().frame(width: 34, height: 34).frame(width: 44, height: 44).accessibilityLabel(Copy.phoneNewSessionSending())
        } else {
            Button(action: send) {
                Image(systemName: "arrow.up").font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(canSend ? Color.accentColor : Color(.systemGray3)))
                    // the button is 44 pt to the finger, though it is drawn 34
                    .frame(width: 44, height: 44).contentShape(Circle())
            }
            .disabled(canSend == false)
            .accessibilityLabel(Copy.newSessionSend())
            // while a turn is open the message is held, and says so
            .accessibilityHint(running ? Copy.phoneChatQueued() : "")
        }
    }
}

/// A chip inside the message box: what the message will be sent with (the branch, the agent), a button that opens the choice. `leading` is its mark.
struct BoxChip<Leading: View>: View {
    let title: String
    /// What VoiceOver says: the chip's meaning and its value, which `title` alone does not give.
    let label: String
    let action: () -> Void
    @ViewBuilder let leading: Leading

    var body: some View {
        Button(action: action) {
            HStack(spacing: Tokens.Space.s5) {
                leading
                Text(title).lineLimit(1).truncationMode(.middle)
                Glyph(.chevronDown, size: 9).foregroundStyle(.tertiary)
            }
            .scaledFont(13, weight: .medium)
            .padding(.horizontal, Tokens.Space.s10).frame(height: 32)
            .background(Capsule().fill(Color.primary.opacity(0.08)))
            // 44 pt to the finger
            .padding(.vertical, 6).contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue(title)
    }
}
