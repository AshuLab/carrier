import CarrierCore
import CarrierUI
import SwiftUI

/// The Mac's Chat page as far as the phone has it: the room of the text, what the conversation shows and what a message does while the agent works.
struct ChatSettings: View {
    @AppStorage(Preference.chatLineSpacing) private var lineSpacing
    @AppStorage(Preference.chatMessageSpacing) private var messageSpacing
    @AppStorage(Preference.chatShowReasoning) private var showsReasoning
    @AppStorage(Preference.chatWhileWorking) private var whileWorking

    var body: some View {
        SettingsGroup(id: "layout", title: Copy.chatSettingsLayout()) {
            SettingsTabRow(id: "line-spacing", title: Copy.chatSettingsLineSpacing(), detail: Copy.chatSettingsLineSpacingDetail()) {
                ChoicePopUp(label: Copy.chatSettingsLineSpacing(), options: ChatLineSpacing.allCases.map { (value: $0, title: $0.title()) }, selection: $lineSpacing)
            }
            SettingsTabRow(id: "message-spacing", title: Copy.chatSettingsMessageSpacing(), detail: Copy.chatSettingsMessageSpacingDetail()) {
                ChoicePopUp(label: Copy.chatSettingsMessageSpacing(), options: MessageSpacing.allCases.map { (value: $0, title: $0.title()) }, selection: $messageSpacing)
            }
            // the feed's own views, so the sample cannot drift from the chat
            SettingsPreview {
                VStack(alignment: .leading, spacing: messageSpacing.gap) {
                    UserMessage(id: "settings-preview", text: Copy.phoneSettingsPreviewQuestion(), time: nil)
                    PhoneMarkdownView(text: Copy.phoneSettingsPreviewAnswer(), key: "settings-preview")
                }
            }
        }
        SettingsGroup(id: "conversation", title: Copy.chatSettingsConversation()) {
            SettingsTabRow(id: "show-reasoning", title: Copy.chatSettingsShowReasoning(), detail: Copy.chatSettingsShowReasoningDetail()) {
                Toggle(Copy.chatSettingsShowReasoning(), isOn: $showsReasoning).labelsHidden()
            }
        }
        SettingsGroup(id: "message-box", title: Copy.chatSettingsMessageBox()) {
            SettingsTabRow(id: "while-the-agent-works", title: Copy.chatSettingsWhileWorking(), detail: Copy.chatSettingsWhileWorkingDetail()) {
                ChoicePopUp(
                    label: Copy.chatSettingsWhileWorking(), options: [(value: WhileWorking.queue, title: Copy.chatSettingsQueueIt()), (value: .interrupt, title: Copy.chatSettingsInterrupt())],
                    selection: $whileWorking)
            }
        }
    }
}
