import CarrierCore
import Foundation

/// The conversation of a call: where it is seen, and what the person answers in it.
extension CallController {
    /// The session of the call under way, or of the last one.
    var lastCall: SessionKey? {
        let mac = HostConnections.shared.thisMac.id
        return conversation?.key ?? ReferenceCatalog.of(mac).sessions.filter { $0.call && $0.archived == false }.max { $0.lastActiveAt < $1.lastActiveAt }.map { SessionKey(host: mac, id: $0.id) }
    }

    /// Every call this Mac's server keeps, newest first.
    var log: [CallEntry] {
        let held = HostConnections.shared.thisMac.sessions
        return callLog((held?.active ?? []) + (held?.archived ?? []))
    }

    func showConversation() { if let lastCall { CallWindowController.shared.show(lastCall) } }

    /// Whether this is the conversation of the call under way.
    func isOn(_ key: SessionKey) -> Bool { active && conversation?.key == key }

    func answer(_ request: ApprovalCard, allow: Bool) {
        guard let conversation else { return }
        Task { await conversation.answer(request.approvalId, choice: allow ? request.allowChoice : request.declineChoice) }
    }

    /// Writes in the log how long the call lasted and what it was about.
    func keep() {
        guard let answeredAt, let id = conversation?.key.id else { return }
        let (client, seconds, name) = (HostConnections.shared.thisMac.client, Int((stoppedAt ?? Date()).timeIntervalSince(answeredAt)), callName(saidSoFar))
        Task {
            do {
                try await client.endCall(id, seconds: seconds)
                if let name { try await client.rename(id, String(name.prefix(200))) }
            } catch { callLog("how long the call lasted could not be kept: \(error)") }
        }
    }

    /// With no call and its window closed nobody would see the operator ask for permission: the turn that asks is stopped.
    func settle() {
        guard active == false, let conversation else { return }
        let call = calls
        Task {
            while call == calls, active == false, CallWindowController.shared.isOpen == false {
                await conversation.poll()
                guard call == calls, active == false, conversation.busy || conversation.waitsForPermission else { return }
                if conversation.waitsForPermission { return await conversation.stop() }
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    /// What sounds at a moment, for the drawing: the call's voice or the person's.
    func sound(at moment: Date) -> VoiceSound {
        if let said = audio?.said(at: moment), phase == .speaking || said != VoiceTrack.silence { return VoiceSound(bands: said, agent: true) }
        return VoiceSound(bands: muted ? VoiceTrack.silence : audio?.heard(at: moment) ?? VoiceTrack.silence)
    }

    /// A call that stopped on a failure leaves the menu bar: its card is what tells why.
    func showIcon() {
        let stopped = if case .stopped = phase { true } else { false }
        IconController.shared?.setCall(active && stopped == false ? CallIcon(time: answeredAt.map { CallIcon.time(Int(Date().timeIntervalSince($0))) }, asks: request != nil) : nil)
    }
}
