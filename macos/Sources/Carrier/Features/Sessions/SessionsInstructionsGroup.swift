import CarrierCore
import CarrierUI
import SwiftUI

/// The person's own instructions, which every session of this host is told (`instructions` of `sessions.json`). It saves as the rest of the page does: once the person pauses or
/// leaves the field. Over the limit nothing is saved, and the counter says it; a text that could not be saved stays in the field.
struct SessionsInstructionsGroup: View {
    @Binding var text: String
    /// The text is the one `sessions.json` has
    let saved: Bool
    let disabled: Bool
    let failure: String?
    let save: () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        let length = sessionInstructionsLength(text)
        let over = length > sessionInstructionsLimit
        SettingsGroup(id: "your-instructions", title: Copy.sessionsSettingsInstructions(), footer: Copy.sessionsSettingsInstructionsFooter()) {
            SettingsStackedRow(id: "add-your-own-instructions", title: Copy.sessionsSettingsInstructionsAdd(), detail: Copy.sessionsSettingsInstructionsDetail(), first: true) {
                VStack(alignment: .leading, spacing: Tokens.Space.s6) {
                    TextEditor(text: $text).scaledFont(13).scrollContentBackground(.hidden).frame(height: 130)
                        .overlay(alignment: .topLeading) {
                            if text.isEmpty { Text(Copy.sessionsSettingsInstructionsPlaceholder()).foregroundStyle(.tertiary).padding(.leading, Tokens.Space.s5).allowsHitTesting(false) }
                        }
                        .settingsField(focused: $focused)
                        .writingToolsBehavior(.disabled)
                        .disabled(disabled)
                        .accessibilityLabel(Copy.sessionsSettingsInstructionsAdd())
                    HStack(spacing: Tokens.Space.s8) {
                        if over {
                            ProblemLine(text: Copy.sessionsSettingsInstructionsTooLong(max: sessionInstructionsLimit), size: 11)
                        } else if saved, text.isEmpty == false {
                            Text(Copy.sessionsSettingsInstructionsSaved())
                        }
                        Spacer(minLength: Tokens.Space.none)
                        Text(Copy.sessionsSettingsInstructionsCount(used: length, max: sessionInstructionsLimit)).foregroundStyle(over ? Color.orange : Color.secondary)
                    }
                    .scaledFont(11).foregroundStyle(.secondary)
                }
            }
        }
        .problem(failure)
        .onChange(of: focused) { _, now in if now == false { save() } }
        // a window closed while the field has the focus tells no one: what was typed is saved after a pause too
        .task(id: text) {
            try? await Task.sleep(for: .seconds(1))
            if Task.isCancelled == false { save() }
        }
        .onDisappear(perform: save)
    }
}
