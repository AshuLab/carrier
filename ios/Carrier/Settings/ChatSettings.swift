import CarrierCore
import CarrierUI
import SwiftUI

/// The Mac's Chat page as far as the phone has it: the room of the text, what the conversation shows and what a message does while the agent works.
/// The two spacings and the message box's choice have a screen of their own (`SettingsChoiceScreen`), where the sample is.
struct ChatSettings: View {
    @AppStorage(Preference.chatLineSpacing) private var lineSpacing
    @AppStorage(Preference.chatMessageSpacing) private var messageSpacing
    @AppStorage(Preference.chatShowReasoning) private var showsReasoning
    @AppStorage(Preference.chatWhileWorking) private var whileWorking

    private var whileWorkingTitle: String {
        switch whileWorking {
        case .steer: Copy.chatSettingsSteer()
        case .queue: Copy.chatSettingsQueueIt()
        case .interrupt: Copy.chatSettingsInterrupt()
        }
    }

    var body: some View {
        SettingsGroup(id: "layout", title: Copy.chatSettingsLayout()) {
            ChoiceRow(choice: .lineSpacing, id: "line-spacing", title: Copy.chatSettingsLineSpacing(), value: lineSpacing.title())
            ChoiceRow(choice: .messageSpacing, id: "message-spacing", title: Copy.chatSettingsMessageSpacing(), value: messageSpacing.title())
        }
        SettingsGroup(id: "conversation", title: Copy.chatSettingsConversation()) {
            SettingsTabRow(id: "show-reasoning", title: Copy.chatSettingsShowReasoning(), detail: "") {
                Toggle(Copy.chatSettingsShowReasoning(), isOn: $showsReasoning).labelsHidden()
            }
        }
        SettingsGroup(id: "message-box", title: Copy.chatSettingsMessageBox()) {
            ChoiceRow(
                choice: .whileWorking, id: "while-the-agent-works", title: Copy.chatSettingsWhileWorking(),
                value: whileWorkingTitle)
        }
    }
}
