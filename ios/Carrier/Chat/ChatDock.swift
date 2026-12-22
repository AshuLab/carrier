import CarrierCore
import CarrierUI
import SwiftUI

struct ChatDock: View {
    let model: ConversationModel
    let list: SessionsList
    @AppStorage(Preference.chatWhileWorking) private var whileWorking

    var body: some View {
        VStack(spacing: Tokens.Space.s8) {
            if model.loaded, model.takesMessages, model.deleted(in: list) == false, let queued = model.queued {
                QueuedMessageBar(
                    text: messagePreview(queued), edit: { model.editQueued() },
                    sendNow: whileWorking == .interrupt ? nil : { Task { await model.sendQueuedNow() } }, remove: { model.cancelQueued() }
                )
                .padding(.horizontal, Tokens.Space.s12).padding(.bottom, Tokens.Space.s8)
                .moving(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity)
        .smoothly(value: model.queued)
    }
}
