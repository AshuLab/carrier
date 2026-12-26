import CarrierCore
import CarrierUI
import SwiftUI

struct ConversationDock: View {
    @Bindable var model: ConversationModel
    @Binding var attachNotice: String?
    /// Without the box there is nothing to wake the session with, and the window's edge is under the dock.
    var hasBox = true
    var dictation = DictationController.shared
    @AppStorage(Preference.appearanceMessageWidth) private var messageWidth
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var appears: AnyTransition { reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity) }

    var body: some View {
        VStack(spacing: Tokens.Space.s8) {
            if model.loaded, model.archived == false || model.takesMessages == false {
                if model.takesMessages, let queued = model.queued {
                    QueuedMessageBar(
                        text: messagePreview(queued), edit: { model.editQueued() },
                        sendNow: model.canSendQueuedNow ? { Task { await model.sendQueuedNow() } } : nil, remove: { model.cancelQueued() }
                    )
                    .transition(appears)
                }
                notices
                DockApproval(model: model, appears: appears)
                // the box has it, where there is one
                if hasBox == false, model.showsStop {
                    Button(Copy.chatStop()) { Task { await model.stop() } }.buttonStyle(CarrierButtonStyle(.glass)).transition(appears)
                }
            }
        }
        .animation(.smooth(duration: 0.25), value: pendingApprovals(model.rows).first?.approvalId)
        .animation(.smooth(duration: 0.25), value: model.queued)
        .animation(.smooth(duration: 0.25), value: hasBox == false && model.showsStop)
        .animation(.smooth(duration: 0.25), value: model.asleep)
        .animation(.smooth(duration: 0.25), value: model.folderGone)
        .animation(.smooth(duration: 0.25), value: model.optionRefusal)
        .animation(.smooth(duration: 0.25), value: model.refusal?.shown())
        .animation(.smooth(duration: 0.25), value: attachNotice)
        .animation(.smooth(duration: 0.25), value: dictation.session.failure(for: model.dictationOwner)?.cause)
        .padding(.horizontal, Tokens.Space.s40).padding(.bottom, hasBox ? Tokens.Space.none : Tokens.Space.s12)
        .frame(maxWidth: messageWidth.points).frame(maxWidth: .infinity)
    }

    @ViewBuilder private var notices: some View {
        if model.takesMessages {
            if model.folderGone {
                DockNotice(icon: .trash, title: folderGoneNotice().title, line: folderGoneNotice().detail).transition(appears)
            } else if model.asleep, hasBox {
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
        if model.takesMessages { BoxNotices(dictation: dictation, owner: model.dictationOwner, attachNotice: $attachNotice) }
    }
}

private struct DockApproval: View {
    @Bindable var model: ConversationModel
    let appears: AnyTransition

    var body: some View {
        let approvals = pendingApprovals(model.rows)
        if let card = approvals.first {
            ApprovalCardView(
                card: card, behind: approvals.count - 1, draft: $model[answerDraft: card.approvalId], answering: model.isAnswering(card.approvalId),
                takesCommandReturn: model.boxIsEmpty,
                answer: { approval, choice, answers in Task { await model.answer(approval, choice: choice, answers: answers) } }
            ) { CodeBlockView(language: card.tool, code: $0) }
            .environment(\.alertSurface, .glass)
            .transition(appears)
        }
    }
}

extension ConversationModel {
    var dictationOwner: String { "session:\(key.stored)" }
}
