import Foundation
import Testing

@testable import CarrierCore

// What an unsent New session keeps when the person leaves or the server is slow to answer: files still on their way, a server that is out of reach, and words typed while the message goes.

private let pendingId = "3f2b6a52-8f5e-4a63-9d5b-0a1d2c3e4f50"

/// A one-shot gate the fake host waits at, and the test opens.
private actor Gate {
    private var open = false
    private var waiting: [CheckedContinuation<Void, Never>] = []
    func wait() async { if open == false { await withCheckedContinuation { waiting.append($0) } } }
    func release() {
        open = true
        waiting.forEach { $0.resume() }
        waiting = []
    }
}

private struct Saved: Sendable {
    let text: String
    let files: [String]
}

private final class KeepHost: SessionsHost, @unchecked Sendable {
    private let lock = NSLock()
    private var kept: [Saved] = []
    private var down = false
    let failure: ControlError
    init(failure: ControlError = .closed) { self.failure = failure }
    private var opening = false
    let upload = Gate()
    let open = Gate()
    var saves: [Saved] { lock.withLock { kept } }
    var opens: Bool { lock.withLock { opening } }
    /// The server is out of reach: every request fails as a closed connection does.
    var unreachable: Bool {
        get { lock.withLock { down } }
        set { lock.withLock { down = newValue } }
    }
    private func reach() throws { if unreachable { throw failure } }

    func uploadAttachment(_ file: URL, progress: @escaping @Sendable (Int64) -> Void) async throws -> HostAttachment {
        await upload.wait()
        try reach()
        return HostAttachment(id: pendingId, path: "/host/pending/\(pendingId)/\(file.lastPathComponent)")
    }
    func discardAttachment(_ id: String) async throws {}
    func saveNewDraft(id: String?, text: String, files: [DraftAttachmentRecord], references: [DraftReferenceRecord], plan: NewSessionDraftPlanRecord, updatedAt: Int?) async throws -> NewSessionDraftRecord? {
        try reach()
        lock.withLock { kept.append(Saved(text: text, files: files.map(\.name))) }
        return NewSessionDraftRecord(id: id ?? "8a1d2c3e-8f5e-4a63-9d5b-0a1d2c3e4f50", text: text, files: files, references: references, plan: plan)
    }

    func agents() async throws -> [ChatAgent] {
        try reach()
        return [ChatAgent(name: "claude", harness: "claude", found: true)]
    }
    func open(plan: SessionPlan) async throws -> String {
        lock.withLock { opening = true }
        await open.wait()
        return "5d1f7c3a-0b6e-4a52-9a1d-3c7e8b2f4a01"
    }
    func workspace(_ folder: String) async throws -> WorkspaceInfo {
        try reach()
        return WorkspaceInfo(folder: folder, git: false)
    }
    func fetch(_ folder: String, ifStale: Bool) async throws -> WorkspaceInfo { WorkspaceInfo(folder: folder, git: false) }
    func suggestName(_ folder: String) async throws -> String { "" }
    func checkName(_ folder: String, _ name: String) async throws -> NameCheck { NameCheck(valid: true, free: true) }
    func list(archived: Bool) async throws -> [SessionRecord] { [] }
    func resume(_ id: String) async throws {}
    func send(_ id: String, _ text: String) async throws {}
    func send(_ id: String, _ text: String, command: String?) async throws {}
    func interrupt(_ id: String) async throws {}
    func archive(_ id: String, _ archived: Bool) async throws {}
    func delete(_ id: String) async throws {}
    func githubRepos(page: Int) async throws -> GithubReposPage { throw ControlError.closed }
    func deletePreview(_ ids: [String]) async throws -> [SessionDeletePreview] { [] }
    func answer(_ id: String, approval: String, choice: String, answers: [String: String]?) async throws {}
    func events(_ id: String, after: Int, limit: Int) async throws -> ChatEvents { ChatEvents(events: [], cursor: after, options: [], commands: []) }
    func setOption(_ id: String, option: String, value: String) async throws {}
}

private func file(_ name: String) throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("keep-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let url = folder.appendingPathComponent(name)
    try Data(count: 10).write(to: url)
    return url
}

@MainActor private func draft(_ host: KeepHost) async -> NewSessionModel {
    let model = NewSessionModel(host: host, hostId: "studio", log: { _ in }, bundle: english.bundle, locale: english.locale)
    model.start(in: "/w/api", host: "studio")
    await model.load()
    return model
}

/// A picker with no server: these drafts are made by hand.
@MainActor private func connections() -> HostConnections {
    let scratch = NSTemporaryDirectory() + "carrier-keep-\(UUID().uuidString)"
    return HostConnections(registry: ServerRegistry(file: StateFile(fileURL: URL(fileURLWithPath: scratch + "/servers.json"), label: "servers"), tokens: MemoryTokenStore(), thisMac: false))
}

@MainActor private func until(_ done: () -> Bool) async {
    for _ in 0..<3000 where done() == false { try? await Task.sleep(for: .milliseconds(5)) }
}

@MainActor @Test func leavingWhileAFileIsStillGoingUpKeepsItInTheDraft() async throws {
    let host = KeepHost()
    let model = await draft(host)
    model.text = "Look at this"
    model.uploads.attach([try file("shot.jpg")])
    let save = Task { await model.saveDraftToServer() }
    // the words are kept at once, without waiting for the file
    await until { host.saves.isEmpty == false }
    #expect(host.saves.first?.text == "Look at this")
    await host.upload.release()
    _ = await save.value
    #expect(host.saves.last?.files == ["shot.jpg"] && host.saves.last?.text == "Look at this")
}

@MainActor @Test func leavingWhileTheServerIsOutOfReachSavesOnceItAnswersAgain() async throws {
    let host = KeepHost()
    let model = await draft(host)
    model.text = "Do not lose me"
    host.unreachable = true
    var chat: NewChat? = NewChat(picker: NewSessionPicker(connections: connections()), draft: model, pause: .milliseconds(1))
    await chat?.leave().value
    #expect(host.saves.isEmpty)
    // the screen is gone; the saving goes on
    chat = nil
    host.unreachable = false
    await until { host.saves.isEmpty == false }
    #expect(host.saves.first?.text == "Do not lose me")
}

@MainActor @Test func aFileThatDidNotReachTheServerGoesAgainAfterThePersonLeft() async throws {
    let host = KeepHost()
    let model = await draft(host)
    host.unreachable = true
    await host.upload.release()
    model.uploads.attach([try file("shot.jpg")])
    await model.uploads.settled()
    #expect(model.files.first?.problem != nil)
    let chat = NewChat(picker: NewSessionPicker(connections: connections()), draft: model, pause: .milliseconds(1))
    await chat.leave().value
    host.unreachable = false
    await until { host.saves.last?.files == ["shot.jpg"] }
    #expect(host.saves.last?.files == ["shot.jpg"])
}

@MainActor @Test func whatIsTypedWhileTheFirstMessageGoesReachesTheSessionsBox() async throws {
    let host = KeepHost()
    let model = await draft(host)
    model.text = "Fix it"
    let chat = NewChat(picker: NewSessionPicker(connections: connections()), draft: model)
    let send = Task { await chat.send() }
    await until { host.opens }
    model.text = "Fix it and then test it"
    await host.open.release()
    await send.value
    let key = try #require(chat.sent)
    let conversation = ConversationModel(hosts: { _ in host }, key: key, log: { _ in })
    chat.seed(conversation)
    #expect(chat.firstMessage == "Fix it" && conversation.draft == "and then test it")
    // a screen rebuilt later (the phone folded) does not bring back words already sent or erased
    let rebuilt = ConversationModel(hosts: { _ in host }, key: key, log: { _ in })
    chat.seed(rebuilt)
    #expect(rebuilt.draft == "")
}

@MainActor @Test(arguments: [ControlError.closed, .timeout, .unanswered])
func aServerThatDropsWhileTheDraftIsReadSendsNothingUntilALaterReadGetsThrough(failure: ControlError) async throws {
    let host = KeepHost(failure: failure)
    host.unreachable = true
    let model = await draft(host)
    model.text = "Fix it"
    #expect(model.stalled && model.canSendBox == false)
    host.unreachable = false
    await model.load()
    #expect(model.stalled == false && model.canSendBox && model.folder == "/w/api" && model.workspace != nil && model.workspaceProblem == nil)
}

@MainActor @Test func aDiscardedDraftIsNotBroughtBackByASaveThatWaitedForItsFile() async throws {
    let host = KeepHost()
    let model = await draft(host)
    model.text = "Never mind"
    model.uploads.attach([try file("shot.jpg")])
    let picker = NewSessionPicker(connections: connections())
    let chat = NewChat(picker: picker, draft: model, pause: .milliseconds(1))
    let first = chat.leave()
    await until { model.savedDraftId != nil }
    let row = NewSessionDraftRow(host: "studio", record: NewSessionDraftRecord(id: try #require(model.savedDraftId), text: "Never mind", plan: NewSessionDraftPlanRecord(workspaceKind: .none)))
    picker.forget(row)
    await host.upload.release()
    await first.value
    try? await Task.sleep(for: .milliseconds(50))
    #expect(host.saves.count == 1)
}

@MainActor @Test func aDraftDiscardedWhileItsScreenIsOpenIsNotSavedAsItLeaves() async throws {
    let host = KeepHost()
    let model = await draft(host)
    model.text = "Never mind"
    let picker = NewSessionPicker(connections: connections())
    let chat = NewChat(picker: picker, draft: model, pause: .milliseconds(1))
    await chat.save()
    let row = NewSessionDraftRow(host: "studio", record: NewSessionDraftRecord(id: try #require(model.savedDraftId), text: "Never mind", plan: NewSessionDraftPlanRecord(workspaceKind: .none)))
    #expect(chat.holds(row))
    let before = host.saves.count
    picker.forget(row, open: chat)
    #expect(chat.holds(row) == false && model.text == "")
    await chat.leave().value
    #expect(host.saves.dropFirst(before).allSatisfy { $0.text == "" })
}

@MainActor @Test func resumingADraftStillBeingSavedCarriesOnWithItsFileStillGoingUp() async throws {
    let host = KeepHost()
    let model = await draft(host)
    model.text = "Look at this"
    model.uploads.attach([try file("shot.jpg")])
    let picker = NewSessionPicker(connections: connections())
    let first = NewChat(picker: picker, draft: model, pause: .milliseconds(1)).leave()
    await until { model.savedDraftId != nil }
    let row = NewSessionDraftRow(host: "studio", record: NewSessionDraftRecord(id: try #require(model.savedDraftId), text: "Look at this", plan: NewSessionDraftPlanRecord(workspaceKind: .none)))
    // the app's other screens share the picker, so they find the one that was left
    let again = NewChat(picker: NewSessionPicker(connections: connections(), sharing: picker), start: .draft(row))
    await again.prepare()
    #expect(again.draft === model && again.draft?.files.first?.uploading != nil)
    await host.upload.release()
    await first.value
    #expect(host.saves.last?.files == ["shot.jpg"])
}
