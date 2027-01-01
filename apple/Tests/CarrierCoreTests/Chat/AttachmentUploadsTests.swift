import CoreGraphics
import Foundation
import ImageIO
import Testing

@testable import CarrierCore

// A file dropped on the box goes to the host of the session, whichever it is: the chunks and their requests, the state of a chip while it goes (progress, a refusal, a file that is gone), taking
// the host's copy away, a draft that changes host, the wait before a send, and the whole thing against the fixture host over its Unix socket.

private let fixtures = testPaths().fixtures
private let fixedId = "3f2b6a52-8f5e-4a63-9d5b-0a1d2c3e4f50"

private func temporaryFolder() throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("uploads-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder
}

// MARK: chunks and requests

@Test func anIdThatIsNotAUUIDNeverGoesOnTheWire() {
    #expect(throws: ControlError.self) { try AttachmentRequest.finish(id: "../x").fields }
    #expect(throws: ControlError.self) { try AttachmentRequest.discard(id: "").fields }
}

/// The exchanges the host's test wrote (`src/sessions/attachment-uploads.test.ts`): the app's requests are the same JSON, and its replies decode.
@Test func theAppWritesTheRequestsTheHostsGoldenHasAndReadsItsReplies() throws {
    let file = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: fixtures.appendingPathComponent("attachment-upload.json"))) as? [[String: Any]])
    let mine: [AttachmentRequest] = [
        .begin(name: "Informe ñ.txt", size: 9), .put(id: fixedId, offset: 0, data: "SG9sYSA="), .put(id: fixedId, offset: 5, data: "bXVuZA=="), .finish(id: fixedId), .discard(id: fixedId),
        .begin(name: "../x", size: 1), .begin(name: "big.bin", size: attachmentSizeLimit + 1),
    ]
    #expect(file.count == mine.count)
    for (exchange, request) in zip(file, mine) {
        let written = try #require(JSONSerialization.jsonObject(with: Data(("{\"cmd\":\"\(request.command)\"" + (try request.fields) + "}").utf8)) as? NSDictionary)
        #expect(written == (exchange["request"] as? NSDictionary))
    }
    func data<Reply: Decodable>(_ at: Int, _ type: Reply.Type) throws -> Reply {
        let reply = try #require(file[at]["reply"] as? [String: Any])
        return try JSONDecoder().decode(Reply.self, from: JSONSerialization.data(withJSONObject: try #require(reply["data"])))
    }
    #expect(try data(0, BegunAttachment.self).attachment == fixedId)
    #expect(try data(1, ReceivedChunk.self).received == 5 && data(2, ReceivedChunk.self).received == 9)
    #expect(try data(3, FinishedAttachment.self).path == "/carrier/sessions/pending/\(fixedId)/Informe ñ.txt")
    // the refusals carry codes the app has words for, in both languages
    for at in [5, 6] {
        let reply = try #require(file[at]["reply"] as? [String: Any])
        let code = try #require(reply["code"] as? String)
        let params = TextParam.read(reply["params"])
        #expect(Copy.text(code, params, bundle: english.bundle, locale: english.locale) != nil && Copy.text(code, params, bundle: spanish.bundle, locale: spanish.locale) != nil)
    }
    #expect(Copy.text("attachment.tooBig", ["megabytes": 25], bundle: english.bundle, locale: english.locale) == "The file is too big: the host keeps at most 25 MB")
    #expect(Copy.text("attachment.tooBig", ["megabytes": 25], bundle: spanish.bundle, locale: spanish.locale) == "El archivo es demasiado grande: el servidor guarda como máximo 25 MB")
}

// MARK: the chip of a file that goes

/// A host that uploads as the test says: each upload runs `script`, which may report progress, wait, fail or answer; what is discarded is kept.
private final class UploadHost: SessionsHost, @unchecked Sendable {
    private let lock = NSLock()
    private var uploaded: [URL] = []
    private var discards: [String] = []
    private var cancelled = 0
    var script: @Sendable (URL, @Sendable (Int64) -> Void) async throws -> HostAttachment = { url, _ in HostAttachment(id: UUID().uuidString.lowercased(), path: "/host/pending/x/\(url.lastPathComponent)") }
    var uploads: [URL] { lock.withLock { uploaded } }
    var discarded: [String] { lock.withLock { discards } }
    var cancellations: Int { lock.withLock { cancelled } }

    func uploadAttachment(_ file: URL, progress: @escaping @Sendable (Int64) -> Void) async throws -> HostAttachment {
        lock.withLock { uploaded.append(file) }
        do { return try await script(file, progress) } catch let error as CancellationError {
            lock.withLock { cancelled += 1 }
            throw error
        }
    }
    func discardAttachment(_ id: String) async throws { lock.withLock { discards.append(id) } }

    func agents() async throws -> [ChatAgent] { [] }
    func open(plan: SessionPlan) async throws -> String { "" }
    func workspace(_ folder: String) async throws -> WorkspaceInfo { WorkspaceInfo(folder: folder, git: false) }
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

@MainActor private final class FilesBox: AttachmentBox { var files: [AttachedFile] = [] }

/// A one-shot gate a script can wait at, and the test open.
private actor Gate {
    private var open = false
    private var waiting: [CheckedContinuation<Void, Never>] = []
    func wait() async { if open == false { await withCheckedContinuation { waiting.append($0) } } }
    func release() { open = true; waiting.forEach { $0.resume() }; waiting = [] }
}

@MainActor private struct Rig {
    let folder: URL
    let box = FilesBox()
    let host = UploadHost()
    var other = UploadHost()
    var now = Date(timeIntervalSince1970: 1_800_000_000)
    let uploads: AttachmentUploads
    let current: Current

    @MainActor final class Current { var host: UploadHost; var now: Date; init(host: UploadHost, now: Date) { (self.host, self.now) = (host, now) } }

    init() throws {
        folder = try temporaryFolder()
        current = Current(host: host, now: now)
        let current = current
        uploads = AttachmentUploads(box: box, carrierFolder: folder.appendingPathComponent("carrier").path, now: { current.now }) { current.host }
    }

    func file(_ name: String, bytes: Int = 10) throws -> URL {
        let url = folder.appendingPathComponent(name)
        try Data(count: bytes).write(to: url)
        return url
    }
}

@MainActor @Test func aDroppedFileShowsItsProgressThenNamesThePathTheHostSaid() async throws {
    let rig = try Rig()
    defer { try? FileManager.default.removeItem(at: rig.folder) }
    let gate = Gate()
    rig.host.script = { url, progress in
        progress(5)
        await gate.wait()
        return HostAttachment(id: fixedId, path: "/host/sessions/pending/\(fixedId)/\(url.lastPathComponent)")
    }
    let url = try rig.file("shot.png", bytes: 10)
    #expect(rig.uploads.attach([url]))
    var chip = try #require(rig.box.files.first)
    #expect(chip.uploading == 0 && chip.kind == .image && chip.source == url.standardizedFileURL.path && chip.copy == nil)
    #expect(rig.uploads.isUploading && chip.detail(bundle: english.bundle, locale: english.locale) == "Uploading · 0%")
    // the message leaves a file that is not there yet out
    #expect(messageWithAttachments("look", files: rig.box.files) == "look")
    for _ in 0..<3000 where rig.box.files.first?.uploading != 5 { try await Task.sleep(for: .milliseconds(10)) }
    chip = try #require(rig.box.files.first)
    #expect(chip.uploading == 5 && chip.detail(bundle: english.bundle, locale: english.locale) == "Uploading · 50%")
    await gate.release()
    await rig.uploads.settled()
    chip = try #require(rig.box.files.first)
    // the chip is the same one (its id did not change), its path is the host's and the original is kept for a second upload
    #expect(chip.id == url.standardizedFileURL.path && chip.path == "/host/sessions/pending/\(fixedId)/shot.png" && chip.uploading == nil && chip.problem == nil)
    #expect(chip.copy == HostCopy(id: fixedId, at: rig.current.now) && chip.local == url.standardizedFileURL.path && rig.uploads.isUploading == false)
    #expect(chip.detail(bundle: english.bundle, locale: english.locale) == "10 bytes")
    #expect(messageWithAttachments("look", files: rig.box.files) == "look\n\nAttached files:\n- /host/sessions/pending/\(fixedId)/shot.png")
}

@MainActor @Test func aFileDroppedTwiceIsOneChipAndAFolderIsNotUploaded() async throws {
    let rig = try Rig()
    defer { try? FileManager.default.removeItem(at: rig.folder) }
    let url = try rig.file("a.txt")
    let sub = rig.folder.appendingPathComponent("fixtures")
    try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
    #expect(rig.uploads.attach([url, sub]))
    await rig.uploads.settled()
    #expect(rig.uploads.attach([url]) == false && rig.box.files.count == 2)
    #expect(rig.host.uploads == [url.standardizedFileURL])
    let folder = try #require(rig.box.files.last)
    #expect(folder.kind == .folder && folder.path == sub.standardizedFileURL.path && folder.copy == nil && folder.uploading == nil)
}

@MainActor @Test func aFileThatIsGoneOrTooBigOrCarriersOwnIsNotSentAndSaysWhy() async throws {
    let rig = try Rig()
    defer { try? FileManager.default.removeItem(at: rig.folder) }
    let big = try rig.file("big.bin")
    let handle = try FileHandle(forWritingTo: big)
    try handle.truncate(atOffset: UInt64(attachmentSizeLimit) + 1)
    try handle.close()
    #expect(rig.uploads.attach([rig.folder.appendingPathComponent("gone.pdf"), big]))
    await rig.uploads.settled()
    #expect(rig.box.files.map(\.problem) == [.missing, .tooBig(attachmentSizeLimit + 1)] && rig.host.uploads.isEmpty && rig.uploads.isUploading == false)
}

@MainActor @Test func aRefusalOfTheHostStaysOnTheChipInItsWordsAndTheFileIsLeftOutOfTheMessage() async throws {
    let rig = try Rig()
    defer { try? FileManager.default.removeItem(at: rig.folder) }
    rig.host.script = { _, _ in throw ControlError.remote(Refusal(code: "attachment.tooBig", params: ["megabytes": 25], text: "The file is too big")) }
    rig.uploads.attach([try rig.file("a.txt")])
    await rig.uploads.settled()
    var chip = try #require(rig.box.files.first)
    #expect(chip.uploading == nil && chip.copy == nil)
    #expect(chip.problemText(bundle: english.bundle, locale: english.locale) == "The file is too big: the host keeps at most 25 MB")
    #expect(messageWithAttachments("hi", files: rig.box.files) == "hi")
    // a host that does not answer says so
    rig.host.script = { _, _ in throw ControlError.closed }
    rig.uploads.attach([try rig.file("b.txt")])
    await rig.uploads.settled()
    chip = try #require(rig.box.files.last)
    #expect(chip.problem == .refused(.hostNotAnswering) && chip.problemText(bundle: english.bundle, locale: english.locale) == "The sessions service is not answering")
    // a file this Mac could not read says it could not be uploaded
    rig.host.script = { _, _ in throw CocoaError(.fileReadUnknown) }
    rig.uploads.attach([try rig.file("c.txt")])
    await rig.uploads.settled()
    #expect(rig.box.files.last?.problem == .notUploaded && rig.box.files.last?.problemText(bundle: english.bundle, locale: english.locale) == "Could not upload")
    #expect(rig.box.files.last?.problemText(bundle: spanish.bundle, locale: spanish.locale) == "No se pudo subir")
}

@MainActor @Test func takingAChipOutCancelsAnUploadThatRunsAndTakesAwayTheCopyOfOneThatIsDone() async throws {
    let rig = try Rig()
    defer { try? FileManager.default.removeItem(at: rig.folder) }
    let gate = Gate()
    rig.host.script = { url, _ in
        if url.lastPathComponent == "slow.bin" {
            try await Task.sleep(for: .seconds(30))
            await gate.wait()
        }
        return HostAttachment(id: fixedId, path: "/host/\(url.lastPathComponent)")
    }
    rig.uploads.attach([try rig.file("slow.bin"), try rig.file("quick.bin")])
    // a machine under load takes longer than any fixed wait: the test waits for what it checks, up to ten seconds
    func within(_ condition: () -> Bool) async throws {
        for _ in 0..<1000 where condition() == false { try await Task.sleep(for: .milliseconds(10)) }
    }
    try await within { rig.box.files.first { $0.name == "slow.bin" }?.uploading != nil && rig.box.files.first { $0.name == "quick.bin" }?.copy != nil }
    let slow = try #require(rig.box.files.first { $0.name == "slow.bin" })
    let quick = try #require(rig.box.files.first { $0.name == "quick.bin" })
    #expect(slow.uploading != nil && quick.copy != nil)
    rig.uploads.remove(slow)
    rig.uploads.remove(quick)
    try await within { rig.box.files.isEmpty && rig.host.cancellations == 1 && rig.host.discarded == [fixedId] }
    #expect(rig.box.files.isEmpty && rig.host.cancellations == 1 && rig.host.discarded == [fixedId])
}

@MainActor @Test func aFileThatArrivesAfterItsChipWentIsTakenAwayAtOnce() async throws {
    let rig = try Rig()
    defer { try? FileManager.default.removeItem(at: rig.folder) }
    let gate = Gate()
    rig.host.script = { _, _ in
        await gate.wait()
        return HostAttachment(id: fixedId, path: "/host/a.txt")
    }
    rig.uploads.attach([try rig.file("a.txt")])
    rig.box.files.removeAll()
    await gate.release()
    await rig.uploads.settled()
    for _ in 0..<3000 where rig.host.discarded != [fixedId] { try await Task.sleep(for: .milliseconds(10)) }
    #expect(rig.host.discarded == [fixedId])
}

@MainActor @Test func whenTheHostChangesEachCopyIsTakenAwayAndTheFilesGoAgainToTheNewHostFromWhereTheyWereDropped() async throws {
    let rig = try Rig()
    defer { try? FileManager.default.removeItem(at: rig.folder) }
    rig.host.script = { url, _ in HostAttachment(id: fixedId, path: "/mac/\(url.lastPathComponent)") }
    rig.other.script = { url, _ in HostAttachment(id: "4f2b6a52-8f5e-4a63-9d5b-0a1d2c3e4f51", path: "/studio/\(url.lastPathComponent)") }
    let url = try rig.file("a.txt")
    let history = AttachedFile(path: "/mac/sessions/data/s/attachments/1/old.txt", kind: .log)
    rig.uploads.attach([url])
    await rig.uploads.settled()
    rig.box.files.append(history)
    #expect(rig.box.files.first?.path == "/mac/a.txt")
    let old = rig.host
    rig.current.host = rig.other
    rig.uploads.moved(from: old)
    #expect(rig.box.files.first?.uploading == 0 && rig.box.files.first?.copy == nil)
    await rig.uploads.settled()
    #expect(rig.box.files.first?.path == "/studio/a.txt" && rig.box.files.first?.copy?.id == "4f2b6a52-8f5e-4a63-9d5b-0a1d2c3e4f51")
    for _ in 0..<3000 where old.discarded != [fixedId] { try await Task.sleep(for: .milliseconds(10)) }
    #expect(old.discarded == [fixedId] && rig.other.uploads == [url.standardizedFileURL])
    // a chip with no original to upload from is left as it is
    #expect(rig.box.files.last == history)
}

@MainActor @Test func anUploadLeftBehindThatFailsLateDoesNotTouchTheOneThatTookItsPlace() async throws {
    let rig = try Rig()
    defer { try? FileManager.default.removeItem(at: rig.folder) }
    let gate = Gate()
    let ended = LockedFlag()
    rig.host.script = { _, _ in
        await gate.wait()
        defer { ended.set() }
        throw ControlError.closed
    }
    rig.uploads.attach([try rig.file("a.txt")])
    for _ in 0..<1000 where rig.host.uploads.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
    let old = rig.host
    rig.current.host = rig.other
    rig.uploads.moved(from: old)
    await rig.uploads.settled()
    await gate.release()
    for _ in 0..<1000 where ended.value == false { try await Task.sleep(for: .milliseconds(10)) }
    try await Task.sleep(for: .milliseconds(100))
    #expect(rig.box.files.first?.problem == nil && rig.box.files.first?.copy != nil)
}

@MainActor @Test func aCopyTheHostMayHaveSweptIsUploadedAgainBeforeTheSendAndTheSendWaits() async throws {
    let rig = try Rig()
    defer { try? FileManager.default.removeItem(at: rig.folder) }
    var made = 0
    rig.host.script = { url, _ in HostAttachment(id: UUID().uuidString.lowercased(), path: "/host/\(url.lastPathComponent)") }
    let url = try rig.file("a.txt")
    rig.uploads.attach([url])
    await rig.uploads.settled()
    // a young copy is left alone
    rig.current.now.addTimeInterval(AttachmentUploads.staleAfter - 60)
    #expect(rig.uploads.refreshStale() == false && rig.host.uploads.count == 1)
    // an old one goes up again, and the send waits for it
    rig.current.now.addTimeInterval(120)
    #expect(rig.uploads.refreshStale() && rig.box.files.first?.uploading == 0 && rig.uploads.isUploading)
    await rig.uploads.settled()
    #expect(rig.host.uploads.count == 2 && rig.box.files.first?.copy?.at == rig.current.now && made == 0)
    // the original is gone too: the chip says so and the send waits for the person to see it
    rig.current.now.addTimeInterval(AttachmentUploads.staleAfter + 60)
    try FileManager.default.removeItem(at: url)
    #expect(rig.uploads.refreshStale() && rig.box.files.first?.problem == .missing && rig.uploads.isUploading == false)
    made += 1
}

@MainActor @Test func aFileMadeToBeDroppedIsRemovedOnceItsUploadEnded() async throws {
    let rig = try Rig()
    defer { try? FileManager.default.removeItem(at: rig.folder) }
    let url = try rig.file("Image.png")
    let removed = LockedFlag()
    rig.uploads.attach([url]) { removed.set() }
    await rig.uploads.settled()
    for _ in 0..<3000 where removed.value == false { try await Task.sleep(for: .milliseconds(10)) }
    #expect(removed.value)
}

@MainActor @Test func aFileMadeToBeDroppedStaysWhenItsUploadFailedSoItCanGoAgain() async throws {
    let rig = try Rig()
    defer { try? FileManager.default.removeItem(at: rig.folder) }
    let good = rig.host.script
    rig.host.script = { _, _ in throw ControlError.closed }
    let url = try rig.file("Image.png")
    let removed = LockedFlag()
    rig.uploads.attach([url]) { removed.set() }
    await rig.uploads.settled()
    try await Task.sleep(for: .milliseconds(100))
    let chip = try #require(rig.box.files.first)
    #expect(removed.value == false && chip.problem != nil)
    rig.host.script = good
    rig.uploads.begin(id: chip.id, from: URL(fileURLWithPath: try #require(chip.source)))
    await rig.uploads.settled()
    #expect(rig.box.files.first?.problem == nil && rig.box.files.first?.copy != nil)
}

private final class LockedFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var flag = false
    var value: Bool { lock.withLock { flag } }
    func set() { lock.withLock { flag = true } }
}

@Test func theFilesOfAMessageSentToAnotherHostAreNotLookedForOnThisMacsDisk() {
    let here = sentFile(at: "/nowhere/gone.pdf", host: ServerChoice.thisMacID, carrierFolder: "/c")
    #expect(here.problem == .missing && here.onHost == false)
    let there = sentFile(at: "/srv/carrier/sessions/data/s/attachments/1/gone.pdf", host: "studio", carrierFolder: "/c")
    #expect(there.problem == nil && there.kind == .pdf && there.name == "gone.pdf" && there.onHost && there.local == nil)
    #expect(sentFile(at: "/srv/work/fixtures/", host: "studio", carrierFolder: "/c").kind == .folder)
}

// MARK: against the fixture host

@Test func aFileOfSeveralChunksGoesToTheFixtureHostOverItsSocketAndIsTakenAwayAgain() async throws {
    let server = try FixtureServer(fixtures: fixtures.path)
    defer { server.stop() }
    let client = SessionsClient(socketPath: { server.sessionsSocketPath })
    let folder = try temporaryFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let content = Data((0..<(attachmentChunkBytes * 2 + 123)).map { UInt8(truncatingIfNeeded: $0 &* 31) })
    let url = folder.appendingPathComponent("Informe ñ.bin")
    try content.write(to: url)
    let seen = Seen()
    let uploaded = try await client.uploadAttachment(url) { seen.add($0) }
    #expect(uploaded.path == CarrierPlaces(folder: server.home).sessionsPending + "/\(uploaded.id)/Informe ñ.bin")
    #expect(try Data(contentsOf: URL(fileURLWithPath: uploaded.path)) == content)
    #expect(seen.all == [Int64(attachmentChunkBytes), Int64(attachmentChunkBytes * 2), Int64(content.count)])
    try await client.discardAttachment(uploaded.id)
    #expect(FileManager.default.fileExists(atPath: uploaded.path) == false)
    // discarding what is not there is no error
    try await client.discardAttachment(uploaded.id)
    // the empty file is a file
    let empty = folder.appendingPathComponent("empty.txt")
    try Data().write(to: empty)
    let nothing = try await client.uploadAttachment(empty) { _ in }
    #expect(try Data(contentsOf: URL(fileURLWithPath: nothing.path)).isEmpty)
}

@Test func theFixtureHostRefusesAFileItWillNotKeepInTheWordsOfTheRealOne() async throws {
    let server = try FixtureServer(fixtures: fixtures.path)
    defer { server.stop() }
    let client = SessionsClient(socketPath: { server.sessionsSocketPath })
    let folder = try temporaryFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    // a name with a newline would break the list of files of a message
    let odd = folder.appendingPathComponent("a\nb.txt")
    try Data(count: 4).write(to: odd)
    do {
        _ = try await client.uploadAttachment(odd) { _ in }
        Issue.record("the name was taken")
    } catch let ControlError.remote(refusal) {
        #expect(refusal.code == "attachment.nameInvalid")
    }
    let big = folder.appendingPathComponent("big.bin")
    try Data().write(to: big)
    let handle = try FileHandle(forWritingTo: big)
    try handle.truncate(atOffset: UInt64(attachmentSizeLimit) + 1)
    try handle.close()
    do {
        _ = try await client.uploadAttachment(big) { _ in }
        Issue.record("the file was taken")
    } catch let ControlError.remote(refusal) {
        #expect(refusal.code == "attachment.tooBig" && refusal.params["megabytes"] == 25)
    }
    #expect(((try? FileManager.default.contentsOfDirectory(atPath: CarrierPlaces(folder: server.home).sessionsPending)) ?? []).isEmpty)
}

@MainActor @Test func aDroppedFileGoesThroughTheRealClientToTheFixtureHostAndTheMessageNamesItsPath() async throws {
    let server = try FixtureServer(fixtures: fixtures.path)
    defer { server.stop() }
    let client = SessionsClient(socketPath: { server.sessionsSocketPath })
    let folder = try temporaryFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let box = FilesBox()
    let uploads = AttachmentUploads(box: box, carrierFolder: folder.path) { client }
    let url = folder.appendingPathComponent("notes.md")
    try Data("hola".utf8).write(to: url)
    uploads.attach([url])
    #expect(uploads.isUploading)
    await uploads.settled()
    let chip = try #require(box.files.first)
    #expect(chip.problem == nil && chip.copy != nil && chip.path.hasPrefix(CarrierPlaces(folder: server.home).sessionsPending + "/"))
    #expect(try String(contentsOfFile: chip.path, encoding: .utf8) == "hola")
    #expect(messageWithAttachments("see", files: box.files) == "see\n\nAttached files:\n- \(chip.path)")
    uploads.remove(chip)
    for _ in 0..<3000 where FileManager.default.fileExists(atPath: chip.path) { try await Task.sleep(for: .milliseconds(10)) }
    #expect(FileManager.default.fileExists(atPath: chip.path) == false && box.files.isEmpty)
}

private final class Seen: @unchecked Sendable {
    private let lock = NSLock()
    private var sent: [Int64] = []
    var all: [Int64] { lock.withLock { sent } }
    func add(_ bytes: Int64) { lock.withLock { sent.append(bytes) } }
}

// MARK: the iPhone's box

/// A PNG of `width` by `height` pixels, as a picture picked in the library arrives.
private func png(_ width: Int, _ height: Int) throws -> Data {
    let context = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.setFillColor(red: 0.2, green: 0.5, blue: 0.9, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    let out = NSMutableData()
    let target = try #require(CGImageDestinationCreateWithData(out, "public.png" as CFString, 1, nil))
    CGImageDestinationAddImage(target, try #require(context.makeImage()), nil)
    #expect(CGImageDestinationFinalize(target))
    return out as Data
}

private func size(of data: Data) throws -> (Int, Int) {
    let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
    let info = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
    return (info[kCGImagePropertyPixelWidth] as? Int ?? 0, info[kCGImagePropertyPixelHeight] as? Int ?? 0)
}

@Test func aBigPictureIsScaledToTheLongSideAndASmallOneIsKeptAsItIs() throws {
    let big = try #require(scaledJPEG(try png(4000, 3000)))
    #expect(try size(of: big) == (2048, 1536))
    #expect(try size(of: #require(scaledJPEG(try png(3000, 4000)))) == (1536, 2048))
    #expect(try size(of: #require(scaledJPEG(try png(300, 200)))) == (300, 200))
    #expect(big.starts(with: [0xFF, 0xD8]))
    #expect(scaledJPEG(Data("not a picture".utf8)) == nil)
}

@Test func theBoxSendsWhenSomethingIsToGoEveryFileIsUpAndNoneFailed() {
    var up = AttachedFile(path: "/a.jpg", kind: .image)
    var going = AttachedFile(path: "/b.jpg", kind: .image)
    going.uploading = 10
    var failed = AttachedFile(path: "/c.jpg", kind: .image)
    failed.problem = .notUploaded
    #expect(phoneBoxCanSend(text: "  ", files: []) == false && phoneBoxCanSend(text: "hi", files: []))
    // a picture alone is a message
    #expect(phoneBoxCanSend(text: "", files: [up]))
    #expect(phoneBoxCanSend(text: "hi", files: [up, going]) == false)
    #expect(phoneBoxCanSend(text: "hi", files: [up, failed]) == false)
    up.uploading = nil
    #expect(messageWithAttachments("", files: [up]).trimmingCharacters(in: .whitespacesAndNewlines) == "Attached files:\n- /a.jpg")
    #expect(splitAttachments("Attached files:\n- /a.jpg").paths == ["/a.jpg"])
}

@MainActor @Test func aPickedPictureIsAttachedAsAScaledJPEGAndAFailedChipGoesAgain() async throws {
    let rig = try Rig()
    defer { try? FileManager.default.removeItem(at: rig.folder) }
    rig.host.script = { _, _ in throw ControlError.closed }
    #expect(await rig.uploads.attachPhoto(try png(3000, 1000)))
    #expect(await rig.uploads.attachPhoto(Data("nope".utf8)) == false)
    await rig.uploads.settled()
    let chip = try #require(rig.box.files.first)
    let source = try #require(chip.source)
    defer { try? FileManager.default.removeItem(atPath: (source as NSString).deletingLastPathComponent) }
    #expect(rig.box.files.count == 1 && chip.kind == .image && chip.name.hasSuffix(".jpg") && chip.problem == .refused(.hostNotAnswering))
    #expect(try size(of: Data(contentsOf: URL(fileURLWithPath: source))) == (2048, 683))
    // the host answers now: the chip goes again from its file and ends up whole
    rig.host.script = { url, _ in HostAttachment(id: fixedId, path: "/host/\(url.lastPathComponent)") }
    rig.uploads.retry(chip)
    #expect(rig.box.files.first?.problem == nil && rig.box.files.first?.uploading == 0)
    await rig.uploads.settled()
    #expect(rig.box.files.first?.copy?.id == fixedId && rig.box.files.first?.uploading == nil)
    // a chip that did not fail is not sent again
    rig.uploads.retry(try #require(rig.box.files.first))
    #expect(rig.host.uploads.count == 2)
}

@Test func aChosenFileIsCopiedUnderItsNameAndAFolderOrAMissingOneOrABigOneIsNot() throws {
    let folder = try temporaryFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let file = folder.appendingPathComponent("notes.pdf")
    try Data("pdf".utf8).write(to: file)
    guard case .copied(let copy) = chooseFile(file) else { Issue.record("not copied"); return }
    defer { try? FileManager.default.removeItem(at: copy.deletingLastPathComponent()) }
    #expect(copy.lastPathComponent == "notes.pdf" && copy != file && (try? Data(contentsOf: copy)) == Data("pdf".utf8))
    #expect(chooseFile(file, limit: 2) == .tooBig(name: "notes.pdf", size: 3))
    #expect(chooseFile(folder) == .folder(name: folder.lastPathComponent))
    #expect(chooseFile(folder.appendingPathComponent("gone.txt")) == .unreadable(name: "gone.txt"))
}

@MainActor @Test func chosenFilesBecomeChipsAndWhatCannotGoIsToldOrShownAsTooBig() async throws {
    let rig = try Rig()
    defer { try? FileManager.default.removeItem(at: rig.folder) }
    rig.host.script = { url, _ in HostAttachment(id: fixedId, path: "/host/\(url.lastPathComponent)") }
    let big = try rig.file("clip.mov", bytes: Int(attachmentSizeLimit) + 1)
    let told = await rig.uploads.attachChosen([try rig.file("a.zip"), big, rig.folder])
    await rig.uploads.settled()
    #expect(told == [Copy.phoneAttachRejectedFolder(name: rig.folder.lastPathComponent)])
    #expect(rig.box.files.map(\.name) == ["a.zip", "clip.mov"])
    #expect(rig.box.files[0].copy != nil && rig.box.files[0].problem == nil)
    #expect(rig.box.files[1].problem == .tooBig(attachmentSizeLimit + 1) && rig.box.files[1].source == nil)
    #expect(rig.host.uploads.count == 1)
    #expect(phoneBoxCanSend(text: "", files: rig.box.files) == false)
    rig.uploads.remove(rig.box.files[1])
    #expect(rig.box.files.count == 1)
    if let source = rig.box.files[0].source { try? FileManager.default.removeItem(atPath: (source as NSString).deletingLastPathComponent) }
}

@Test func aFilesThumbnailHasASymbolByWhatItIs() {
    func symbol(_ path: String) -> String { phoneFileSymbol(AttachedFile(path: path, kind: attachmentKind(ofExtension: (path as NSString).pathExtension))) }
    #expect(symbol("/a/IMG_1.MOV") == "film" && symbol("/a/b.mp4") == "film")
    #expect(symbol("/a/b.pdf") == "doc.richtext" && symbol("/a/b.zip") == "doc.zipper" && symbol("/a/b.jpg") == "photo")
    #expect(symbol("/a/b.docx") == "doc" && symbol("/a/b") == "doc")
}

// MARK: over the kept connection of a remote host

private func remoteClient(_ remote: RemoteHostServer) throws -> SessionsClient {
    let url = try #require(URL(string: "\(remote.url)/sessions"))
    return SessionsClient(address: { .webSocket(url: url, token: "") })
}

@Test func filesGoOverTheConnectionTheAppAlreadyHasOneAtATime() async throws {
    let remote = try RemoteHostServer(.serving(version: "0.47.0"))
    defer { remote.stop() }
    let client = try remoteClient(remote)
    let folder = try temporaryFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    _ = try await client.list(archived: false)
    let open = Seen()
    try await withThrowingTaskGroup(of: Void.self) { group in
        for at in 0..<6 {
            let url = folder.appendingPathComponent("\(at).zip")
            try Data(count: attachmentChunkBytes + at).write(to: url)
            group.addTask {
                let done = try await client.uploadAttachment(url) { _ in
                    open.add(Int64((try? FileManager.default.contentsOfDirectory(atPath: remote.pending).filter { $0.hasSuffix(".part") }.count) ?? 0))
                }
                #expect(FileManager.default.contents(atPath: done.path)?.count == attachmentChunkBytes + at)
            }
        }
        try await group.waitForAll()
    }
    #expect(remote.accepted == 1 && remote.closed == 0)
    #expect(open.all.allSatisfy { $0 <= 1 })
}

@Test func anUploadThatIsCancelledOrCannotBeReadLeavesTheConnectionOpenAndNothingOnTheHost() async throws {
    let remote = try RemoteHostServer(.serving(version: "0.47.0"))
    defer { remote.stop() }
    let client = try remoteClient(remote)
    let folder = try temporaryFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appendingPathComponent("big.zip")
    try Data(count: attachmentChunkBytes * 40).write(to: url)
    let (started, starting) = AsyncStream.makeStream(of: Void.self)
    let upload = Task { try await client.uploadAttachment(url) { _ in starting.finish() } }
    for await _ in started {}
    upload.cancel()
    await #expect(throws: CancellationError.self) { try await upload.value }
    await #expect(throws: CocoaError.self) { try await client.uploadAttachment(folder.appendingPathComponent("gone.zip")) { _ in } }
    for _ in 0..<1000 where try FileManager.default.contentsOfDirectory(atPath: remote.pending).isEmpty == false { try await Task.sleep(for: .milliseconds(10)) }
    #expect(try FileManager.default.contentsOfDirectory(atPath: remote.pending).isEmpty)
    _ = try await client.list(archived: false)
    #expect(remote.accepted == 1 && remote.closed == 0)
}

/// A remote host the app is connected to, and files to send it.
private struct RemoteRig {
    let remote: RemoteHostServer
    let client: SessionsClient
    let folder: URL

    init() async throws {
        remote = try RemoteHostServer(.serving(version: "0.47.0"))
        client = try remoteClient(remote)
        folder = try temporaryFolder()
        _ = try await client.list(archived: false)
    }

    func file(_ name: String, chunks: Int) throws -> URL {
        let url = folder.appendingPathComponent(name)
        try Data((0..<(attachmentChunkBytes * chunks)).map { UInt8(truncatingIfNeeded: $0 &* 31) }).write(to: url)
        return url
    }

    func within(_ condition: () async -> Bool) async throws {
        for _ in 0..<1000 where await condition() == false { try await Task.sleep(for: .milliseconds(10)) }
    }

    var kept: [String] { (try? FileManager.default.contentsOfDirectory(atPath: remote.pending)) ?? [] }

    func stop() {
        remote.stop()
        try? FileManager.default.removeItem(at: folder)
    }
}

@Test func aFileWhoseConnectionBreaksHalfwayGoesAgainFromItsStart() async throws {
    let rig = try await RemoteRig()
    defer { rig.stop() }
    rig.remote.setUploads(dropAtChunk: 3)
    let url = try rig.file("a.zip", chunks: 4)
    let seen = Seen()
    let done = try await rig.client.uploadAttachment(url) { seen.add($0) }
    #expect(try Data(contentsOf: URL(fileURLWithPath: done.path)) == Data(contentsOf: url))
    let chunk = Int64(attachmentChunkBytes)
    #expect(seen.all == [chunk, chunk * 2, chunk, chunk * 2, chunk * 3, chunk * 4] && rig.remote.accepted == 2)
}

// The host holds an upload with the connection that began it, and with no id nothing else takes it away.
@Test func anUploadWhoseIdIsNotUnderstoodEndsItsConnection() async throws {
    let rig = try await RemoteRig()
    defer { rig.stop() }
    let url = try rig.file("one.zip", chunks: 1)
    rig.remote.beginUploadsOddly(true)
    await #expect(throws: ControlError.badLine) { try await rig.client.uploadAttachment(url) { _ in } }
    rig.remote.beginUploadsOddly(false)
    _ = try await rig.client.uploadAttachment(url) { _ in }
    #expect(rig.remote.accepted == 2)
}

@Test func anUploadCancelledWhileTheHostBeginsItIsTakenAway() async throws {
    let rig = try await RemoteRig()
    defer { rig.stop() }
    rig.remote.setUploads(delay: 0.3)
    let url = try rig.file("a.zip", chunks: 2)
    let upload = Task { try await rig.client.uploadAttachment(url) { _ in } }
    try await rig.within { rig.remote.asks("beginAttachment") == 1 }
    upload.cancel()
    await #expect(throws: CancellationError.self) { try await upload.value }
    try await rig.within { rig.kept.isEmpty }
    #expect(rig.kept.isEmpty && rig.remote.asks("putAttachmentChunk") == 0 && rig.remote.accepted == 1)
}

@Test func aFileThatWaitsItsTurnIsNotSentWhenItIsCancelledOrItsHostIsLetGo() async throws {
    let rig = try await RemoteRig()
    defer { rig.stop() }
    rig.remote.setUploads(delay: 0.05)
    let (first, second) = (try rig.file("a.zip", chunks: 200), try rig.file("b.zip", chunks: 1))
    let link = rig.client.link
    let running = Task { try await rig.client.uploadAttachment(first) { _ in } }
    try await rig.within { rig.remote.asks("putAttachmentChunk") > 0 }
    let cancelled = Task { try await rig.client.uploadAttachment(second) { _ in } }
    let left = Task { try await rig.client.uploadAttachment(second) { _ in } }
    try await rig.within { await link.uploads.waiting.count == 2 }
    cancelled.cancel()
    await link.letGo()
    await #expect(throws: ControlError.closed) { try await running.value }
    await #expect(throws: CancellationError.self) { try await cancelled.value }
    await #expect(throws: ControlError.closed) { try await left.value }
    #expect(rig.remote.asks("beginAttachment") == 1 && rig.remote.accepted == 1)
}

@Test func twoSlowReadsDuringAnUploadThatGoesOnDoNotEndItsConnection() async throws {
    let rig = try await RemoteRig()
    defer { rig.stop() }
    rig.remote.setUploads(delay: 0.02)
    let url = try rig.file("a.zip", chunks: 60)
    let link = rig.client.link
    let seen = Seen()
    let upload = Task { try await rig.client.uploadAttachment(url) { seen.add($0) } }
    for _ in 0..<2 {
        await #expect(throws: ControlError.timeout) { let _: AnyReply = try await link.read("stall", timeout: 0.1) }
        let before = seen.all.count
        try await rig.within { seen.all.count >= before + 2 }
    }
    _ = try await upload.value
    #expect(seen.all.count == 60 && rig.remote.accepted == 1)
}
