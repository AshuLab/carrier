import Foundation
import Observation

// A new session on the phone before its first message: the chat, still empty. The project is picked first (the picker's sheet, or what the way in names), the screen is the chat of the draft, and sending turns that same screen into the
// session's chat. This holds the draft of one such screen: how it was asked for, the project it is on, the session it became, and what is saved of it when the person leaves. Nothing exists on a server until the first message.

/// What the picker's sheet answers.
public enum NewChatChoice: Equatable, Sendable {
    case project(PickerProject)
    /// A session with no project, on this server.
    case scratch(host: String)
}

/// The way into a new session's screen.
public enum NewChatStart {
    /// Picked on the sheet.
    case chosen(NewChatChoice)
    /// A project's folder, named by a project's page or by a session's "New session on <branch>", which cuts a worktree from `branch`.
    case folder(host: String, path: String, branch: String?)
    /// A cancelled preparation gave its plan back.
    case plan(host: String, SessionPlan)
    /// An unsent draft resumed from the list (ADR 0110).
    case draft(NewSessionDraftRow)
}

@MainActor @Observable public final class NewChat {
    /// Reads the servers' projects and makes and moves the draft; the sheet that changes the project lists it.
    public let picker: NewSessionPicker
    /// The draft; nil while the way in is still being followed (`prepare`), and when it found no project (`needsProject`).
    public private(set) var draft: NewSessionModel?
    /// The project the draft is on; nil for a Scratch session and for a folder its server does not list.
    public private(set) var project: PickerProject?
    /// The session has no project: known as soon as it is picked, before the draft has loaded.
    public private(set) var scratch = false
    /// The way in named a project that no server lists (or that did not answer in time): the person picks one.
    public private(set) var needsProject = false
    /// The session the first message made: from then on the screen is its chat.
    public private(set) var sent: SessionKey?
    /// The message that made it, which its chat shows until the server records it.
    public private(set) var firstMessage: String?

    @ObservationIgnored private var start: NewChatStart?
    /// The branch `place` said when the message left: the send blanks the draft, and the bar says the same until the list holds the session.
    private var sentBranch: String?
    /// The send and the saves, one after another: a save that began before another ended would make a second saved draft, and one that began before a send would save the message being sent.
    @ObservationIgnored private var writing: Task<Void, Never>?
    @ObservationIgnored private let pause: Duration

    /// `pause` is the wait between two looks for a server's projects, 100 of them at most.
    public init(picker: NewSessionPicker, start: NewChatStart, pause: Duration = .milliseconds(100)) {
        self.picker = picker
        self.pause = pause
        // what was picked is there at once, so the screen is never drawn without it
        if case .chosen(let choice) = start { choose(choice) } else { self.start = start }
    }

    /// Follows a way in that has to wait for the servers, to its end whatever happens to the screen that asked. Asked again it does nothing.
    public func prepare() async {
        guard let start else { return }
        self.start = nil
        await Task { @MainActor in await follow(start) }.value
    }

    private func follow(_ start: NewChatStart) async {
        switch start {
        case .chosen(let choice):
            choose(choice)
        case .folder(let host, let path, let branch):
            guard let found = await find(path, on: host) else { return needsProject = true }
            guard let made = picker.draft(for: found) else { return needsProject = true }
            if let branch { made.start(in: path, host: host, branch: branch) }
            (project, draft) = (found, made)
        case .plan(let host, let plan):
            // a plan with no folder (a repository, a new project) has no project to open: the person picks one, and the message goes with it
            if let folder = plan.folder, let found = await find(folder, on: host), let made = picker.draft(for: found) {
                made.restore(plan)
                (project, draft) = (found, made)
            } else {
                picker.keep(plan.text)
                needsProject = true
            }
        case .draft(let row):
            if let folder = row.record.plan.folder { _ = await find(folder, on: row.host) }
            guard let made = picker.draft(on: row.host) else { return needsProject = true }
            await made.resumeDraft(row)
            project = made.folder.flatMap { listed($0, on: row.host) }
            scratch = made.scratch
            draft = made
        }
    }

    /// The person picked a project (or Scratch), for the first time or again: the draft moves there with what was written. The project it is on already changes nothing.
    public func choose(_ choice: NewChatChoice) {
        guard sent == nil, draft?.sending != true else { return }
        switch choice {
        case .project(let picked):
            if let draft {
                if draft.hostId == picked.host, draft.folder == picked.row.path { return }
                picker.move(draft, to: picked)
            } else {
                guard let made = picker.draft(for: picked) else { return }
                draft = made
            }
            (project, scratch) = (picked, false)
        case .scratch(let host):
            if let draft {
                if draft.hostId == host, scratch { return }
                guard picker.moveToScratch(draft, on: host) else { return }
            } else {
                guard let made = picker.scratchDraft(on: host) else { return }
                draft = made
            }
            (project, scratch) = (nil, true)
        }
        needsProject = false
    }

    /// The project's name, or Scratch's; empty while nothing is chosen.
    public func name(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        if let project { return project.row.name }
        if scratch { return Copy.sessionScratch(bundle: bundle, locale: locale) }
        return draft?.folder.map { URL(fileURLWithPath: $0).lastPathComponent } ?? ""
    }

    /// Where the session will run, as a chat's bar says it: the server (`server`, nil when there is only one to say), the project and the branch the work starts from.
    public func place(server: String?, bundle: Bundle? = nil, locale: Locale = .current) -> String {
        return [server, name(bundle: bundle, locale: locale), sent == nil ? self.branch : sentBranch].compactMap { $0 }.filter { $0.isEmpty == false }.joined(separator: " · ")
    }

    /// Sends the first message: the server makes the session, and `sent` says which. A refusal leaves the draft with the message and says why (`draft.refusal`).
    public func send() async {
        await write { [self] in
            guard let draft, sent == nil else { return }
            let branch = self.branch
            guard let id = await draft.sendWithFiles() else { return }
            sentBranch = branch
            firstMessage = draft.takeFirstMessage(of: id)
            sent = SessionKey(host: draft.hostId, id: id)
        }
    }

    /// Tells the new session's conversation what is known before its server answers: the message, the agent and its options, so the screen says at once what it was sending with.
    public func seed(_ conversation: ConversationModel) {
        if let agent = draft?.agent { conversation.agent = agent }
        conversation.remembered = draft?.shownOptions ?? []
        if let firstMessage { conversation.show(firstMessage: firstMessage) }
    }

    /// The person leaves the screen: what is written and unsent is kept on the server as a draft, as New session always has; nothing written keeps nothing.
    public func save() async {
        await write { [self] in
            guard let draft, sent == nil else { return }
            await draft.saveDraftToServer()
        }
    }

    private var branch: String? {
        guard let draft else { return nil }
        return draft.worktree ? draft.startPoint?.ref : draft.workspace.flatMap { $0.offersWorktree ? draft.picked ?? $0.branch : nil }
    }

    private func write(_ work: @escaping @MainActor () async -> Void) async {
        let before = writing
        let task = Task { @MainActor in
            await before?.value
            await work()
        }
        writing = task
        await task.value
    }

    private func listed(_ path: String, on host: String) -> PickerProject? {
        picker.sections.first { $0.id == host }?.projects.first { isSameSheetFolder($0.row.path, path, home: $0.home) }
    }

    /// The project at `path` on `host`, waiting for the server to answer and list its projects (100 looks at most); nil when it lists them and this is not one.
    private func find(_ path: String, on host: String) async -> PickerProject? {
        // the sheet's search must not hide the project looked for
        picker.query = ""
        for _ in 0..<100 {
            if let found = listed(path, on: host) { return found }
            if let section = picker.sections.first(where: { $0.id == host }), section.answers, section.loading == false { break }
            try? await Task.sleep(for: pause)
        }
        return listed(path, on: host)
    }
}
