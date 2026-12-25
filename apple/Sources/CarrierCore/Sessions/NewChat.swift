import Foundation
import Observation

// A new session on the phone before its first message: the chat, still empty. The project is picked first (the picker's sheet, or what the way in names), the screen is the chat of the draft, and sending turns that same screen into the
// session's chat. This holds the draft of one such screen: how it was asked for, the project it is on, the session it became, and what is saved of it when the person leaves. Nothing exists on a server until the first message.

/// What the picker's sheet answers.
public enum NewChatChoice: Equatable, Sendable {
    /// A project, or a folder chosen in the folder browser (`NewSessionPicker.folderChoice`).
    case project(PickerProject)
    /// A session with no project, on this server.
    case scratch(host: String)
    /// A new project of this name on this server, made when the first message is sent.
    case newProject(host: String, name: String)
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
    /// The project the draft is on, a stand-in named as the folder for one its server does not list; nil for a Scratch session and for a way in that found no such folder listed.
    public private(set) var project: PickerProject?
    /// The session has no project: known as soon as it is picked, before the draft has loaded.
    public private(set) var scratch = false
    /// There is no draft to show: the way in named a project that no server lists (or that did not answer in time), or its server is gone. The person picks one.
    public private(set) var needsProject = false
    /// The session the first message made: from then on the screen is its chat.
    public private(set) var sent: SessionKey?
    /// The message that made it, which its chat shows until the server records it.
    public private(set) var firstMessage: String?

    /// What was typed while that message was on its way, which the session's box takes.
    @ObservationIgnored private var typedSince: BoxContent?
    @ObservationIgnored private var start: NewChatStart?
    /// The server the way in named.
    @ObservationIgnored private let startHost: String?
    @ObservationIgnored private var preparing: Task<Void, Never>?
    /// The person picked on the sheet: what the way in finds later does not go over it.
    @ObservationIgnored private var picked = false
    /// The last read of the draft's host, and the ask it was for.
    @ObservationIgnored private var loading: (asked: Int, task: Task<Void, Never>)?
    /// Saving again what the server has not taken, and how many times that was called off.
    @ObservationIgnored private var saving: Task<Void, Never>?
    @ObservationIgnored private var calledOff = 0
    /// The branch `place` said when the message left: the send blanks the draft, and the bar says the same until the list holds the session.
    private var sentBranch: String?
    /// The send and the saves, one after another: a save that began before another ended would make a second saved draft, and one that began before a send would save the message being sent.
    @ObservationIgnored private var writing: Task<Void, Never>?
    @ObservationIgnored private let pause: Duration

    /// `pause` is the wait between two looks for a server's projects, 100 of them at most.
    public init(picker: NewSessionPicker, start: NewChatStart, pause: Duration = .milliseconds(100)) {
        self.picker = picker
        self.pause = pause
        startHost = switch start {
        case .chosen(.project(let project)): project.host
        case .chosen(.scratch(let host)), .chosen(.newProject(let host, _)): host
        case .folder(let host, _, _), .plan(let host, _): host
        case .draft(let row): row.host
        }
        // what was picked is there at once, so the screen is never drawn without it
        if case .chosen(let choice) = start { choose(choice) } else { self.start = start }
    }

    /// A screen over a draft that is already made (the tests').
    init(picker: NewSessionPicker, draft: NewSessionModel, pause: Duration = .milliseconds(100)) {
        self.picker = picker
        self.pause = pause
        self.draft = draft
        startHost = nil
    }

    /// The server this screen is about, from the way in on: the draft's once there is one.
    public var hostId: String? { draft?.hostId ?? startHost }

    /// Follows a way in that has to wait for the servers, to its end whatever happens to the screen that asked. Asked again it waits for that same end.
    public func prepare() async {
        if let start {
            self.start = nil
            preparing = Task { @MainActor in await follow(start) }
        }
        await preparing?.value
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
            guard let made = picker.draft(on: host) else {
                picker.keep(plan.text)
                return needsProject = true
            }
            made.restore(plan, filesAsChips: true)
            scratch = plan.workspace == .scratch
            project = plan.folder.flatMap { listed($0, on: host) }
            draft = made
            // kept on the server at once: the message of a cancelled session is nowhere else
            await save()
            // a server read only now: the project's tile comes in when its projects do
            if project == nil, let folder = plan.folder, let found = await find(folder, on: host), picked == false { project = found }
        case .draft(let row):
            // left a moment ago and still being saved: it goes on from what that screen holds
            if let left = picker.left(row), let held = left.draft, left.sent == nil {
                left.stopSaving()
                // a send here waits for a save still running there
                (project, scratch, draft, writing) = (left.project, left.scratch, held, left.writing)
                return
            }
            if let folder = row.record.plan.folder { _ = await find(folder, on: row.host) }
            guard let made = picker.draft(on: row.host) else { return needsProject = true }
            await made.resumeDraft(row)
            // a folder its server does not list (one opened in the folder browser, a new project) still has its name and tile
            project = made.scratch ? nil : made.askedFolder.flatMap { picker.project(at: $0, on: row.host) }
            scratch = made.scratch
            draft = made
        }
    }

    /// The person picked a project (or Scratch), for the first time or again: the draft moves there with what was written. The project it is on already changes nothing.
    public func choose(_ choice: NewChatChoice) {
        guard sent == nil, draft?.sending != true else { return }
        switch choice {
        case .project(let wanted):
            if let draft {
                if draft.hostId == wanted.host, draft.askedFolder == wanted.row.path { return }
                guard picker.move(draft, to: wanted) else { return }
            } else {
                guard let made = picker.draft(for: wanted) else { return needsProject = true }
                draft = made
            }
            (project, scratch) = (wanted, false)
        case .scratch(let host):
            if let draft {
                if draft.hostId == host, scratch { return }
                guard picker.moveToScratch(draft, on: host) else { return }
            } else {
                guard let made = picker.scratchDraft(on: host) else { return needsProject = true }
                draft = made
            }
            (project, scratch) = (nil, true)
        case .newProject(let host, let name):
            if let draft {
                if draft.hostId == host, draft.newProject == name { return }
                guard picker.move(draft, toNewProject: name, on: host) else { return }
            } else {
                guard let made = picker.draft(newProject: name, on: host) else { return needsProject = true }
                draft = made
            }
            (project, scratch) = (draft?.folder.flatMap { picker.project(at: $0, on: host) }, false)
        }
        (needsProject, picked) = (false, true)
    }

    /// Reads what the draft needs of its server, to the end even when the screen's task is cancelled (another tab, the branch screen): a read cut in the middle would leave the folder unread.
    public func load() async {
        guard let draft else { return }
        // two reads of one ask follow each other; a new ask does not wait for the old one's server
        let before = loading.flatMap { $0.asked == draft.starts ? $0.task : nil }
        let task = Task { @MainActor in
            await before?.value
            await draft.load()
            await draft.loadOptions()
            await draft.checkNameAgain()
        }
        loading = (draft.starts, task)
        await task.value
        followFolder()
    }

    /// A folder that turned out to be a second clone of a project is that project for the draft (`choose(folder:)`), and so for the screen.
    private func followFolder() {
        guard let draft, let shown = project, let folder = draft.folder, draft.hostId == shown.host, isSameSheetFolder(shown.row.path, folder, home: shown.home) == false,
            let found = listed(folder, on: draft.hostId)
        else { return }
        project = found
    }

    /// The project's name, or Scratch's; empty while nothing is chosen.
    public func name(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        if let project { return project.row.name }
        if scratch { return Copy.sessionScratch(bundle: bundle, locale: locale) }
        return draft?.workspaceName ?? ""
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
            typedSince = draft.takeTypedSince(of: id)
            sent = SessionKey(host: draft.hostId, id: id)
        }
    }

    /// Tells the new session's conversation what is known before its server answers: the message, the agent and its options, so the screen says at once what it was sending with.
    public func seed(_ conversation: ConversationModel) {
        if let agent = draft?.agent { conversation.agent = agent }
        conversation.remembered = draft?.shownOptions ?? []
        if let firstMessage { conversation.show(firstMessage: firstMessage) }
        if let typedSince {
            conversation.picked = typedSince.references
            conversation.draft = typedSince.text
            self.typedSince = nil
        }
    }

    /// Saves what is written and unsent on the server as a draft, as New session always has; nothing written keeps nothing. False when the server has not got all of it.
    @discardableResult public func save() async -> Bool {
        var kept = true
        await write { [self] in
            guard let draft, sent == nil else { return }
            kept = await draft.saveDraftToServer()
        }
        return kept
    }

    /// The person leaves the screen, or the app goes to the background: saves, and goes on until the server has it, whether the screen lives or not. The task ends with the first try.
    @discardableResult public func leave() -> Task<Void, Never> {
        picker.keep(self)
        let before = calledOff
        return Task { [self] in
            let kept = await save()
            guard before == calledOff else { return }
            if kept { picker.release(self) } else { saveAgain() }
        }
    }

    /// Whether this unsent chat is the saved draft `row`.
    public func holds(_ row: NewSessionDraftRow) -> Bool { sent == nil && draft?.savedDraftId == row.record.id && draft?.savedDraftHost == row.host }

    /// Ends the saving: the draft is on another screen now, or was discarded.
    func stopSaving() {
        calledOff += 1
        saving?.cancel()
        saving = nil
        picker.release(self)
    }

    private func saveAgain() {
        guard saving == nil else { return }
        saving = Task { [self] in
            var wait = pause * 10
            while Task.isCancelled == false, draft?.hostListed == true {
                try? await Task.sleep(for: wait)
                wait = min(wait * 2, .seconds(30))
                guard Task.isCancelled == false else { return }
                draft?.retryFailedUploads()
                if await save() { break }
            }
            guard Task.isCancelled == false else { return }
            saving = nil
            picker.release(self)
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
