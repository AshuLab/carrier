import CarrierCore
import CarrierUI
import Observation
import SwiftUI

/// The text of a pasted card while it is open: edited here, and taken into the card when the popover closes.
@MainActor @Observable final class PastedTextEdit {
    var text: String

    init(text: String) { self.text = text }
}

/// What a pasted text holds, to read and edit in a popover under its card, with what it says of itself and the way to take it out of the message.
struct PastedTextEditor: View {
    @Bindable var edit: PastedTextEdit
    var remove: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s8) {
            HStack {
                Text(Copy.dictationPastedText()).scaledFont(12.5, weight: .semibold)
                Text(PasteSummary(edit.text).stats).scaledFont(11).foregroundStyle(.secondary).lineLimit(1)
                Spacer(minLength: Tokens.Space.s8)
                Button(Copy.dictationTakeItOut(), action: remove).buttonStyle(HoverTextButtonStyle(tint: nil)).accessibilityLabel(Copy.dictationRemovePasted())
            }
            TextEditor(text: $edit.text)
                .scaledFont(11.5, design: .monospaced).scrollContentBackground(.hidden)
                .padding(Tokens.Space.s6)
                .background(RoundedRectangle(cornerRadius: Tokens.Radius.tile).fill(Color.primary.opacity(0.06)))
                .frame(height: 240)
                .accessibilityLabel(Copy.dictationPastedText())
        }
        .padding(Tokens.Space.s12).frame(width: 460)
    }
}
