import Foundation
import Testing
@testable import CarrierCore

private func entry(_ id: String, recognizer: RecognizerID = .fluidAudio, bytes: Int64? = 1_000_000) -> SpeechModel {
    SpeechModel(
        id: id, recognizer: recognizer, name: id, bytes: bytes, languages: ["en"], detectsLanguage: false, partial: .native, licence: "MIT",
        card: URL(string: "https://huggingface.co/x")!
    )
}

private let parakeet = entry("fluidaudio.parakeet")
private let tiny = entry("whisper.tiny", recognizer: .whisper)
private let apple = entry("apple.speech", recognizer: .apple, bytes: nil)

/// What a download does, step by step: writes a file, then waits for `release` (or for a cancel) and ends as scripted.
private actor Script {
    enum End { case succeeds, fails(Error) }
    var ends: [End]
    var reported: [Double] = []
    var released = false

    init(_ ends: [End]) { self.ends = ends }
    func release() { released = true }
    func next() -> End { ends.isEmpty ? .succeeds : ends.removeFirst() }
}

private struct FakeDownloader: ModelDownloader {
    let script: Script
    /// Waits for `release` after the first half; nil goes straight to its end.
    var holds = true

    func download(_ model: SpeechModel, into folder: URL, progress: @MainActor @Sendable (Double) -> Void) async throws {
        try Data(count: 1_000).write(to: folder.appending(path: "weights.bin"))
        await progress(0.5)
        while holds, await script.released == false {
            try await Task.sleep(for: .milliseconds(1))
        }
        let end = await script.next()
        await progress(1)
        if case .fails(let error) = end { throw error }
        try Data(count: 500).write(to: folder.appending(path: "tokenizer.json"))
    }
}

private func temporaryRoot() throws -> URL {
    let root = FileManager.default.temporaryDirectory.appending(path: "carrier-models-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    return root
}

@MainActor private func store(
    _ root: URL, _ script: Script, holds: Bool = true, inUse: String? = nil, log: @escaping @MainActor (DictationFailure) -> Void = { _ in },
    freeSpace: @escaping @MainActor (URL) -> Int64? = { _ in nil }
) -> ModelStore {
    ModelStore(
        root: root, models: { [apple, parakeet, tiny] }, downloader: FakeDownloader(script: script, holds: holds), inUse: { inUse }, log: log,
        freeSpace: freeSpace, bundle: english.bundle, locale: english.locale
    )
}

private func filesUnder(_ root: URL) -> [String] {
    ((FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?.allObjects as? [URL]) ?? [])
        .filter { (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true }.map { $0.resolvingSymlinksInPath().path.replacingOccurrences(of: root.resolvingSymlinksInPath().path + "/", with: "") }.sorted()
}

@MainActor private func waitForProgress(_ store: ModelStore, _ model: SpeechModel) async {
    for _ in 0..<30000 where store.state(of: model) != .downloading(0.5) { try? await Task.sleep(for: .milliseconds(1)) }
}

@MainActor @Test func aModelGoesFromNotDownloadedThroughItsProgressToDownloaded() async throws {
    let root = try temporaryRoot()
    defer { try? FileManager.default.removeItem(at: root) }
    let script = Script([.succeeds])
    let store = store(root, script)
    #expect(store.state(of: parakeet) == .notDownloaded)
    store.download(parakeet.id)
    #expect(store.state(of: parakeet) == .downloading(0))
    await waitForProgress(store, parakeet)
    #expect(store.state(of: parakeet) == .downloading(0.5))
    await script.release()
    await store.settled()
    #expect(store.state(of: parakeet) == .downloaded)
    #expect(filesUnder(root) == ["fluidaudio/parakeet/complete", "fluidaudio/parakeet/tokenizer.json", "fluidaudio/parakeet/weights.bin"])
}

@MainActor @Test func aDeleteFreesTheSpace() async throws {
    let root = try temporaryRoot()
    defer { try? FileManager.default.removeItem(at: root) }
    let store = store(root, Script([.succeeds]), holds: false)
    store.download(parakeet.id)
    await store.settled()
    #expect(store.usedBytes == 1_500)
    #expect(store.delete(parakeet.id))
    #expect(store.state(of: parakeet) == .notDownloaded)
    #expect(store.usedBytes == 0)
    #expect(filesUnder(root).contains { $0.hasPrefix("fluidaudio/parakeet/") } == false)
}

@MainActor @Test func theModelInUseApplesAndTheOnesNotDownloadedHaveNoDelete() async throws {
    let root = try temporaryRoot()
    defer { try? FileManager.default.removeItem(at: root) }
    let store = store(root, Script([.succeeds]), holds: false, inUse: parakeet.id)
    store.download(parakeet.id)
    await store.settled()
    #expect(store.delete(parakeet.id) == false)
    #expect(store.state(of: parakeet) == .downloaded)
    #expect(store.delete(tiny.id) == false)
    #expect(store.state(of: apple) == .downloaded)
    #expect(store.delete(apple.id) == false)
}

@MainActor @Test func nothingOutsideTheListOrAlreadyDownloadedIsDownloaded() async throws {
    let root = try temporaryRoot()
    defer { try? FileManager.default.removeItem(at: root) }
    let store = store(root, Script([.succeeds, .succeeds]), holds: false)
    store.download("fluidaudio.not-listed")
    store.download(apple.id)
    store.download(parakeet.id)
    await store.settled()
    store.download(parakeet.id)
    #expect(store.state(of: parakeet) == .downloaded)
    #expect(filesUnder(root).allSatisfy { $0.hasPrefix("fluidaudio/parakeet/") })
}

@MainActor @Test func aPartialDownloadLeftByAQuitAppIsRemovedAtLaunch() async throws {
    let root = try temporaryRoot()
    defer { try? FileManager.default.removeItem(at: root) }
    let first = store(root, Script([.succeeds]), holds: false)
    first.download(parakeet.id)
    await first.settled()
    let partial = root.appending(path: "whisper/tiny")
    try FileManager.default.createDirectory(at: partial, withIntermediateDirectories: true)
    try Data(count: 700).write(to: partial.appending(path: "weights.bin"))

    let relaunched = store(root, Script([]))
    #expect(FileManager.default.fileExists(atPath: partial.path) == false)
    #expect(relaunched.state(of: tiny) == .notDownloaded)
    #expect(relaunched.state(of: parakeet) == .downloaded)
    #expect(relaunched.usedBytes == 0, "the init counts off the main thread")
    await relaunched.measured()
    #expect(relaunched.usedBytes == 1_500)
}

/// Holds a count until the test lets it end.
private actor Gate {
    private var open = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    func wait() async {
        if open { return }
        await withCheckedContinuation { waiting.append($0) }
    }

    func release() {
        open = true
        waiting.forEach { $0.resume() }
        waiting = []
    }
}

@MainActor @Test func theFixtureDownloaderEndsAndOneEntryFailsWithNoConnection() async throws {
    let root = try temporaryRoot()
    defer { try? FileManager.default.removeItem(at: root) }
    let models = SpeechModelCatalog.fixtureEntries
    let store = ModelStore(root: root, models: { models }, downloader: FixtureModelDownloader(sleep: { _ in }), inUse: { nil },
        bundle: english.bundle, locale: english.locale)
    let failing = try #require(models.first { $0.id == FixtureModelDownloader.failingID })
    let working = try #require(models.first { $0.id != FixtureModelDownloader.failingID })
    store.download(failing.id)
    store.download(working.id)
    await store.settled()
    #expect(store.state(of: failing) == .failed("No connection"))
    #expect(store.state(of: working) == .downloaded)
    #expect(store.usedBytes == (working.bytes ?? 0) / 1000)
}

/// The app makes the store before FluidAudio and Whisper register, so a model that is already on disk joins the list after the store looked.
@MainActor @Test func aModelOnDiskThatJoinsTheListLaterIsDownloadedAndNeverDownloadedOverItself() async throws {
    let root = try temporaryRoot()
    defer { try? FileManager.default.removeItem(at: root) }
    let first = store(root, Script([.succeeds]), holds: false)
    first.download(parakeet.id)
    await first.settled()

    var listed: [SpeechModel] = []
    let script = Script([.fails(DictationFailure("boom"))])
    let late = ModelStore(root: root, models: { listed }, downloader: FakeDownloader(script: script, holds: false), inUse: { nil })
    listed = [apple, parakeet, tiny]
    #expect(late.state(of: parakeet) == .downloaded)
    await late.measured()
    #expect(late.usedBytes == 1_500)
    late.download(parakeet.id)
    await late.settled()
    #expect(late.state(of: parakeet) == .downloaded)
    #expect(await script.ends.count == 1, "the downloader was not called")
    #expect(filesUnder(root) == ["fluidaudio/parakeet/complete", "fluidaudio/parakeet/tokenizer.json", "fluidaudio/parakeet/weights.bin"])
    #expect(late.delete(parakeet.id))
}

@MainActor @Test func aFailedOrCancelledRunNeverRemovesAFolderThatHoldsTheMarker() async throws {
    for failing in [true, false] {
        let root = try temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let script = Script([.fails(DictationFailure("boom"))])
        let store = store(root, script)
        store.download(parakeet.id)
        await waitForProgress(store, parakeet)
        // another copy of the app finished the same model while this one ran
        try Data().write(to: store.folder(for: parakeet).appending(path: ModelStore.marker))
        if failing { await script.release() } else { store.cancel(parakeet.id) }
        await store.settled()
        #expect(filesUnder(root).contains("fluidaudio/parakeet/complete"))
        #expect(store.state(of: parakeet) == .downloaded)
    }
}

@MainActor @Test func aDownloadThatDoesNotFitFailsWithNoSpaceAndStartsNothing() async throws {
    let root = try temporaryRoot()
    defer { try? FileManager.default.removeItem(at: root) }
    var logged: [String] = []
    let script = Script([.succeeds])
    let tight = store(root, script, log: { logged.append($0.cause) }, freeSpace: { _ in parakeet.bytes! - 1 })
    tight.download(parakeet.id)
    await tight.settled()
    #expect(tight.state(of: parakeet) == .failed("No space on the disk"))
    #expect(logged == ["Downloading fluidaudio.parakeet failed: No space on the disk"])
    #expect(await script.ends.count == 1)
    #expect(filesUnder(root).isEmpty)

    let fits = store(root, Script([.succeeds]), holds: false, freeSpace: { _ in parakeet.bytes! })
    fits.download(parakeet.id)
    await fits.settled()
    #expect(fits.state(of: parakeet) == .downloaded)
}

@Test func onlyTheCausesThePersonCanFixAreToldAsTheirOwn() {
    #expect(ModelDownloadFailure(URLError(.notConnectedToInternet)) == .noConnection)
    #expect(ModelDownloadFailure(URLError(.networkConnectionLost)) == .noConnection)
    #expect(ModelDownloadFailure(URLError(.timedOut)) == .noConnection)
    #expect(ModelDownloadFailure(URLError(.badServerResponse)) == nil)
    #expect(ModelDownloadFailure(URLError(.fileDoesNotExist)) == nil)
    #expect(ModelDownloadFailure(URLError(.cancelled)) == nil)
    #expect(ModelDownloadFailure(CocoaError(.fileWriteOutOfSpace)) == .noSpace)
    #expect(ModelDownloadFailure(POSIXError(.ENOSPC)) == .noSpace)
    #expect(ModelDownloadFailure(DictationFailure("boom")) == nil)
}

@Test func theFreeSpaceIsReadFromTheNearestFolderThatExistsOnTheMacAndAskedOfNobodyOnThePhone() throws {
    let missing = FileManager.default.temporaryDirectory.appending(path: "carrier-nothing-\(UUID().uuidString)/app/models")
    #if os(macOS)
    #expect(try #require(ModelStore.availableBytes(at: missing)) > 0)
    #else
    #expect(ModelStore.availableBytes(at: missing) == nil)
    #endif
}

// MARK: in Spanish

@MainActor @Test func aFailedDownloadSaysItsCauseInSpanishWhileTheLogKeepsItsEnglish() async throws {
    for (failure, cause) in [
        (ModelDownloadFailure.noConnection, "Sin conexión"), (.noSpace, "No queda espacio en el disco"), (.didNotCheck, "El archivo no pasó la comprobación"),
        (.other("boom"), "Falló la descarga: boom"),
    ] {
        #expect(failure.cause(bundle: spanish.bundle, locale: spanish.locale) == cause)
    }
    let root = try temporaryRoot()
    defer { try? FileManager.default.removeItem(at: root) }
    var logged: [String] = []
    let script = Script([.fails(ModelDownloadFailure.noConnection)])
    let store = ModelStore(
        root: root, models: { [parakeet] }, downloader: FakeDownloader(script: script, holds: true), inUse: { nil }, log: { logged.append($0.cause) },
        bundle: spanish.bundle, locale: spanish.locale)
    store.download(parakeet.id)
    await script.release()
    await store.settled()
    #expect(store.state(of: parakeet) == .failed("Sin conexión"))
    #expect(logged == ["Downloading fluidaudio.parakeet failed: No connection"])
}

