import CarrierCore
import CarrierUI
import SwiftUI

struct ChatDock: View {
    let model: ConversationModel
    let list: SessionsList
    /// The session was just made and the list does not hold it yet: not holding it is not a deletion.
    var awaited = false
    let offers: HostOffers?
    /// The server does not answer: what needs it is off.
    let offline: Bool

    var body: some View {
        VStack(spacing: Tokens.Space.none) {
            if model.loaded || model.firstMessage != nil, model.deleted(in: list, awaited: awaited) == false {
                if model.takesMessages, let queued = model.queued {
                    docked(QueuedMessageBar(
                        text: messagePreview(queued), offline: offline, edit: { model.editQueued() },
                        sendNow: model.canSendQueuedNow ? { Task { await model.sendQueuedNow() } } : nil, remove: { model.cancelQueued() }
                    ))
                }
                notices
                if pendingApprovals(model.rows).isEmpty == false { docked(ChatApproval(model: model, offline: offline)) }
            }
        }
        .frame(maxWidth: .infinity)
        .smoothly(value: pendingApprovals(model.rows).first?.approvalId)
        .smoothly(value: model.queued)
        .smoothly(value: model.asleep)
        .smoothly(value: model.folderGone)
        .smoothly(value: model.failure)
        .smoothly(value: model.optionRefusal)
        .smoothly(value: model.refusal?.shown())
    }

    @ViewBuilder private var notices: some View {
        if model.takesMessages {
            if model.archived == false {
                if model.folderGone {
                    docked(DockNotice(icon: .trash, title: folderGoneNotice().title, line: folderGoneNotice().detail))
                } else if model.asleep {
                    docked(DockNotice(icon: .sleep, title: closedSessionNotice().title, line: model.wakeOptions.isEmpty ? closedSessionNotice().detail : closedSessionNotice().chosen))
                }
            }
            if let failure = model.failure, model.unreachable == false { docked(DockNotice(.warning, title: Copy.chatProblemReadFailed(), line: failure)) }
            if let refusal = model.optionRefusal { docked(DockNotice(.warning, title: Copy.chatProblemFailed(), line: refusal)) }
        }
        if let refusal = model.refusal, refusal.isConnection == false {
            docked(DockNotice(
                refusal: refusalBanner(agent: offers?.shortName(of: model.agent) ?? model.agent, reason: refusal),
                retry: model.refusedText == nil ? nil : { Task { await model.retry() } }))
        }
    }

    private func docked(_ piece: some View) -> some View {
        piece.padding(.horizontal, Tokens.Space.s12).padding(.bottom, Tokens.Space.s8).moving(.move(edge: .bottom).combined(with: .opacity))
    }
}
