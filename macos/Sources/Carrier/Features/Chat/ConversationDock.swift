import CarrierCore
import CarrierUI
import SwiftUI

struct ConversationDock: View {
    let model: ConversationModel
    @AppStorage(Preference.chatWhileWorking) private var whileWorking
    @AppStorage(Preference.appearanceMessageWidth) private var messageWidth
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: Tokens.Space.s8) {
            if model.loaded, model.takesMessages, model.archived == false, let queued = model.queued {
                QueuedMessageBar(
                    text: messagePreview(queued), edit: { model.editQueued() },
                    sendNow: whileWorking == .interrupt ? nil : { Task { await model.sendQueuedNow() } }, remove: { model.cancelQueued() }
                )
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.smooth(duration: 0.25), value: model.queued)
        .padding(.horizontal, Tokens.Space.s40)
        .frame(maxWidth: messageWidth.points).frame(maxWidth: .infinity)
    }
}
