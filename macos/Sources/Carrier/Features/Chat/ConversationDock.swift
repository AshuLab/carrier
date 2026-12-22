import CarrierCore
import CarrierUI
import SwiftUI

struct ConversationDock: View {
    let model: ConversationModel
    @AppStorage(Preference.chatWhileWorking) private var whileWorking
    @AppStorage(Preference.appearanceMessageWidth) private var messageWidth
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var appears: AnyTransition { reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity) }

    var body: some View {
        VStack(spacing: Tokens.Space.s8) {
            if model.loaded, model.archived == false || model.takesMessages == false {
                if model.takesMessages, let queued = model.queued {
                    QueuedMessageBar(
                        text: messagePreview(queued), edit: { model.editQueued() },
                        sendNow: whileWorking == .interrupt ? nil : { Task { await model.sendQueuedNow() } }, remove: { model.cancelQueued() }
                    )
                    .transition(appears)
                }
                notices
            }
        }
        .animation(.smooth(duration: 0.25), value: model.queued)
        .animation(.smooth(duration: 0.25), value: model.asleep)
        .animation(.smooth(duration: 0.25), value: model.folderGone)
        .animation(.smooth(duration: 0.25), value: model.optionRefusal)
        .animation(.smooth(duration: 0.25), value: model.refusal?.shown())
        .padding(.horizontal, Tokens.Space.s40)
        .frame(maxWidth: messageWidth.points).frame(maxWidth: .infinity)
    }

    @ViewBuilder private var notices: some View {
        if model.takesMessages {
            if model.folderGone {
                DockNotice(icon: .trash, title: folderGoneNotice().title, line: folderGoneNotice().detail).transition(appears)
            } else if model.asleep {
                DockNotice(icon: .sleep, title: closedSessionNotice().title, line: model.wakeOptions.isEmpty ? closedSessionNotice().detail : closedSessionNotice().chosen).transition(appears)
            }
            if let refusal = model.optionRefusal { DockNotice(.warning, title: Copy.chatProblemFailed(), line: refusal).transition(appears) }
        }
        if let refusal = model.refusal {
            if model.refusedText == nil {
                DockNotice(.warning, title: Copy.chatProblemFailed(), line: refusal.shown()).transition(appears)
            } else {
                DockNotice(refusal: refusalBanner(agent: ProviderIdentityStore.shared.shortName(of: model.agent, host: model.key.host), reason: refusal), retry: { Task { await model.retry() } })
                    .transition(appears)
            }
        }
    }
}
