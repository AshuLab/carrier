import CarrierCore
import CarrierUI
import SwiftUI

/// The iPhone's message box, one piece for the new session and the chat: a field that grows with what is written (up to eight lines, then it scrolls), the chips of what runs the message (`chips`: where it works, which agent) and
/// the one round button at the right: send, a spinner while the message is on its way, or stop while a turn is open (`running`) and nothing is written. It is the layer of controls, so it is glass; it sits at the foot of its screen, over the keyboard when it is up.
/// The words it says and what the chips open are the caller's: the box owns the field and the button.
struct PhoneMessageBox<Chips: View>: View {
    @Binding var text: String
    let placeholder: String
    /// The message can be sent now (words, a place, an agent); the button is off otherwise.
    let canSend: Bool
    /// A turn is open: with nothing written the button stops it, and with a message written it sends (the model holds it until the turn ends); the box stays open for the next message.
    var running = false
    /// The message is on its way: the button turns, and a second tap does nothing.
    var sending = false
    /// The field takes the keyboard when the box appears.
    var autofocus = false
    let send: () -> Void
    var stop: () -> Void = {}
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
                button
            }
        }
        .padding(.horizontal, Tokens.Space.s10).padding(.top, Tokens.Space.s8).padding(.bottom, Tokens.Space.s6)
        .glassSurface(.regular, flat: Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .padding(.horizontal, Tokens.Space.s12).padding(.bottom, Tokens.Space.s6)
        .onAppear { if autofocus { focused = true } }
    }

    @ViewBuilder private var button: some View {
        if running, canSend == false {
            Button(action: stop) { round(systemImage: "stop.fill", on: true) }
                .accessibilityLabel(Copy.phoneMessageStop())
        } else if sending {
            ProgressView().frame(width: 34, height: 34).accessibilityLabel(Copy.phoneNewSessionSending())
        } else {
            Button(action: send) { round(systemImage: "arrow.up", on: canSend) }
                .disabled(canSend == false)
                .accessibilityLabel(Copy.newSessionSend())
                // while a turn is open the message is held, and says so
                .accessibilityHint(running ? Copy.phoneChatQueued() : "")
        }
    }

    private func round(systemImage: String, on: Bool) -> some View {
        Image(systemName: systemImage).font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
            .frame(width: 34, height: 34)
            .background(Circle().fill(on ? Color.accentColor : Color(.systemGray3)))
            // the button is 44 pt to the finger, though it is drawn 34
            .frame(width: 44, height: 44).contentShape(Circle())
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
