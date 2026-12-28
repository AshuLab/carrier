import Foundation
import Observation

/// The share sheet: the sessions of every server, the files and words to send, and the one they go to.
@MainActor @Observable public final class ShareModel {
    public struct Target: Identifiable, Equatable, Sendable {
        public let host: ShareAccess.Host
        public let session: SessionRecord
        public var id: String { "\(host.id)/\(session.id)" }
        public var title: String { session.title?.isEmpty == false ? session.title! : Copy.chatSessionUntitled() }
        /// The project's folder: a worktree is told by its repository.
        public var project: String { (folder as NSString).lastPathComponent }
        public var folder: String { session.workspace?.base ?? session.folder }
        public var age: String { timeText(Date(timeIntervalSince1970: Double(session.lastActiveAt) / 1000), now: Date()) }
    }

    /// The most recent first.
    public private(set) var targets: [Target] = []
    /// The servers that did not answer.
    public private(set) var silent: [String] = []
    public private(set) var reading = true
    public private(set) var sending = false
    /// What was shared is still being copied, so the message is not whole.
    public var attaching = true
    /// Why it was not sent.
    public private(set) var problem: String?
    public var files: [AttachedFile] = []
    public var text = ""
    public var search = ""
    public var chosen: Target.ID?
    public let hosts: [ShareAccess.Host]

    public init(_ access: ShareAccess) { hosts = access.hosts }

    public var shown: [Target] {
        let words = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return words.isEmpty ? targets : targets.filter { target in [target.title, target.project, target.host.name].contains { $0.localizedStandardContains(words) } }
    }
    public var canSend: Bool { chosen != nil && sending == false && attaching == false && phoneBoxCanSend(text: text, files: files) }

    private static func client(_ host: ShareAccess.Host) -> SessionsClient { SessionsClient(address: { .remote(host.url, token: host.token, service: .sessions) }) }

    /// Each server's sessions show as they come, so one that is asleep holds nobody back.
    public func read() async {
        await withTaskGroup(of: (ShareAccess.Host, [SessionRecord]?).self) { group in
            for host in hosts { group.addTask { (host, try? await Self.client(host).list(archived: false)) } }
            for await (host, sessions) in group {
                guard let sessions else {
                    silent.append(host.name)
                    continue
                }
                let new = sessions.filter { $0.call == false && $0.state != .preparing }.map { Target(host: host, session: $0) }
                targets = (targets + new).sorted { $0.session.lastActiveAt > $1.session.lastActiveAt }
            }
        }
        reading = false
    }

    /// Uploads the files and sends the message to the session chosen. True once the server took it.
    // shortcut: a second try uploads the files again, and the server sweeps the first copies after a day; keep their paths when big files fail often
    public func send() async -> Bool {
        guard canSend, let target = targets.first(where: { $0.id == chosen }) else { return false }
        (sending, problem) = (true, nil)
        defer { sending = false }
        let client = Self.client(target.host), id = target.session.id
        do {
            var uploaded: [AttachedFile] = []
            for file in files { uploaded.append(AttachedFile(path: try await client.uploadAttachment(URL(fileURLWithPath: file.path)) { _ in }.path, kind: file.kind)) }
            let message = messageWithAttachments(text.trimmingCharacters(in: .whitespacesAndNewlines), files: uploaded).trimmingCharacters(in: .whitespacesAndNewlines)
            if target.session.live == false { try await client.resume(id) }
            do {
                // it joins the turn that runs, or opens one
                try await client.send(id, message, command: nil, references: [], steer: true)
            } catch ControlError.remote(let refusal) where refusal.has("session.closed") {
                try await client.resume(id)
                try await client.send(id, message)
            } catch ControlError.remote(let refusal) where refusal.has("session.notSteerable") || refusal.has("request.invalid") {
                // a server from before steering takes the plain message, and one that cannot take it now says why
                try await client.send(id, message)
            }
            // a sent message clears what was half written in the chat, and this one was not written there
            if let draft = target.session.draft, draft.isEmpty == false { try? await client.setDraft(id, draft: draft) }
            return true
        } catch {
            problem = ConversationModel.words(error)
            return false
        }
    }
}
