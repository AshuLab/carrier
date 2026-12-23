import Foundation
import Testing
@testable import CarrierCore

/// A clock that moves only when a test says so: `sleep` waits for `advance` (shared with `DictationPresentationTests`).
@MainActor final class FakeClock {
    private var waiting: [UUID: (duration: Duration, wake: CheckedContinuation<Void, Error>)] = [:]
    /// How long each sleep asked for.
    private(set) var requested: [Duration] = []

    func sleep(_ duration: Duration) async throws {
        requested.append(duration)
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { waiting[id] = (duration, $0) }
        } onCancel: {
            Task { @MainActor in self.waiting.removeValue(forKey: id)?.wake.resume(throwing: CancellationError()) }
        }
    }

    /// Wakes the sleeps that asked for `duration` or less (all of them with none).
    func advance(past duration: Duration = .seconds(1_000_000)) {
        let due = waiting.filter { $0.value.duration <= duration }
        due.keys.forEach { waiting[$0] = nil }
        due.values.forEach { $0.wake.resume() }
    }
}

/// What the session told VoiceOver, in order.
private final class Said: @unchecked Sendable { var lines: [String] = []; var logged: [String] = [] }

/// A box with a text and a caret, a scripted capture and recognizer, and a clock that stands still.
@MainActor private final class Rig {
    let capture: ScriptedCapture
    let clock = FakeClock()
    let session: DictationSession
    let said = Said()
    var text: String
    var caret: Int
    var tentative: Range<Int>?

    init(text: String = "", caret: Int = 0, capture: ScriptedCapture = ScriptedCapture()) {
        self.capture = capture
        self.text = text
        self.caret = caret
        let clock = clock, said = said
        session = DictationSession(
            capture: capture, sleep: { try await clock.sleep($0) }, announce: { said.lines.append($0) }, log: { said.logged.append($0.cause) },
            bundle: english.bundle, locale: english.locale)
    }

    func dictate(with recognizer: ScriptedRecognizer, owner: String = "box", cleanup: DictationCleanup? = nil) {
        session.start(
            recognizer: recognizer, model: recognizer.models[0],
            into: DictationField(owner: owner, text: { self.text }, caret: { self.caret }, put: { self.text = $0; self.caret = $1; self.tentative = $2 }),
            cleanup: cleanup
        )
    }

    func until(_ what: String = #function, _ condition: () -> Bool) async {
        for _ in 0..<30000 {
            if condition() { return }
            try? await Task.sleep(for: .milliseconds(1))
        }
        Issue.record("never happened: \(what)")
    }

    /// `.listening` is reached once the recognizer reads the audio too, so what it says is heard; the wait for a model that is not ready uses `until`.
    func reaches(_ state: DictationSession.State) async { await until("\(state)") { session.state == state && (state != .listening || session.modelReady) } }
}

@MainActor private enum Point: CaseIterable { case gettingReady, startingTheCapture, listening, transcribing }

@MainActor @Test func aFailureThatIsNotOursIsToldWithItsOwnWords() async {
    struct Odd: LocalizedError { var errorDescription: String? { "the disk is full" } }
    let rig = Rig(capture: ScriptedCapture(startError: Odd()))
    rig.dictate(with: ScriptedRecognizer())
    await rig.reaches(.idle)
    #expect(rig.session.failure(for: "box") == DictationFailure("the disk is full"))
}

private func buffer(_ value: Float) -> AudioBuffer { AudioBuffer(samples: [value, value], sampleRate: 16_000) }

/// A dictation whose model is still loading, with the capture running and a first buffer given.
@MainActor private func gettingReady(_ recognizer: ScriptedRecognizer = ScriptedRecognizer(atAudioEnd: [.final("hola mundo")]), clipped: Bool = true) async -> Rig {
    let rig = Rig()
    recognizer.holdPrepare()
    rig.dictate(with: recognizer)
    await rig.until { rig.session.state == .listening }
    if clipped {
        // the first audio arrives
        var arrived = false
        rig.session.onListening = { arrived = true }
        rig.capture.feed(buffer(0.1))
        await rig.until { arrived }
    }
    return rig
}

@MainActor @Test func aStopWhileTheModelGetsReadyEndsTheCaptureAndTheTextOfWhatWasCapturedIsWrittenOnceItIsReady() async {
    let recognizer = ScriptedRecognizer(atAudioEnd: [.final("hola mundo")])
    let rig = await gettingReady(recognizer)
    rig.session.stop()
    // the capture is over and the model is still loading
    #expect(rig.session.state == .gettingReady && rig.capture.isRunning == false)
    // a second stop is no second end
    rig.session.stop()
    #expect(rig.session.state == .gettingReady && rig.text == "")
    recognizer.releasePrepare()
    await rig.reaches(.idle)
    #expect(recognizer.heard.count == 1 && rig.text == "hola mundo" && rig.session.failure(for: "box") == nil)
    #expect(rig.said.lines.last == "Dictation stopped, 2 words added")
}

@MainActor @Test func aModelNotReadyWhenTheFloorEndsFailsAsADictationThatCouldNotStartAndDropsWhatWasHeard() async {
    let recognizer = ScriptedRecognizer(atAudioEnd: [.final("hola mundo")])
    let rig = await gettingReady(recognizer)
    #expect(rig.clock.requested == [DictationSession.answerFloor])
    rig.clock.advance()
    await rig.reaches(.idle)
    let cause = DictationFailure("The speech model did not get ready in time.")
    #expect(rig.session.failure(for: "box") == cause && rig.said.logged == [cause.cause])
    #expect(rig.said.lines.last == "Dictation failed: \(cause.cause)")
    #expect(rig.text == "" && rig.capture.isRunning == false)
}

@MainActor private enum Reason: CaseIterable { case aClickATypedKeyOrLeaving, anotherDictation }

@MainActor @Test(arguments: Reason.allCases, [PartialText.native, .atTheEnd])
private func everyReasonToStopKeepsWhatWasHeard(reason: Reason, partial: PartialText) async {
    let rig = Rig(text: "uno dos", caret: 4)
    let first = ScriptedRecognizer(partial: partial)
    rig.dictate(with: first)
    await rig.reaches(.listening)
    first.say(.partial(firm: "", tentative: "hola"))
    if partial == .native { await rig.until { rig.text == "uno holados" } }
    switch reason {
    case .aClickATypedKeyOrLeaving: rig.session.stop()
    case .anotherDictation: rig.dictate(with: ScriptedRecognizer(), owner: "another")
    }
    first.say(.final("hola mundo"))
    first.finish()
    await rig.until { rig.text == "uno hola mundodos" && rig.session.owner != "box" }
    #expect(rig.tentative == nil)
    #expect(rig.session.failure(for: "box") == nil)
}

@MainActor @Test(arguments: [PartialText.native, .atTheEnd])
private func cancellingKeepsTheTextThatIsThereAndIgnoresWhatTheRecognizerSaysAfterwards(partial: PartialText) async {
    let rig = Rig(text: "uno dos", caret: 4)
    let recognizer = ScriptedRecognizer(partial: partial)
    rig.dictate(with: recognizer)
    await rig.reaches(.listening)
    recognizer.say(.partial(firm: "", tentative: "hola"))
    if partial == .native { await rig.until { rig.text == "uno holados" } }
    let shown = rig.text
    #expect(rig.session.cancel())
    // it is idle at once, the partial text is final and the audio is gone
    #expect(rig.session.state == .idle)
    #expect(rig.tentative == nil)
    #expect(rig.text == shown)
    #expect(rig.capture.isRunning == false)
    // what the recognizer says after the cancel changes nothing, and a second cancel has nothing to cancel
    recognizer.say(.final("hola mundo"))
    recognizer.finish()
    try? await Task.sleep(for: .milliseconds(20))
    #expect(rig.text == shown)
    #expect(rig.session.cancel() == false)
}

@MainActor @Test func aDictationWritesNoFileAndReleasesTheCaptureWhenItEnds() async throws {
    // the samples of the test are a pattern no other test writes: a file of the temporary folder or the working one that holds it is the audio on disk
    let pattern: Float = 0.123456
    let bytes = withUnsafeBytes(of: [Float](repeating: pattern, count: 64)) { Data($0) }
    // only files written since the test began can hold audio it fed, and the scan runs off the main actor: a temporary folder that other tests fill with thousands of entries would otherwise hold the main actor for seconds and starve every other test waiting on it
    let began = Date().addingTimeInterval(-1)
    func filesWithTheAudio() async -> [String] {
        await Task.detached {
            [NSTemporaryDirectory(), FileManager.default.currentDirectoryPath].flatMap { folder -> [String] in
                let names = (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []
                return names.map { folder + "/" + $0 }.filter { path in
                    let url = URL(fileURLWithPath: path)
                    guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .contentModificationDateKey]), values.isRegularFile == true, (values.contentModificationDate ?? .distantPast) >= began else { return false }
                    guard let data = try? Data(contentsOf: url, options: .mappedIfSafe), data.count < 20_000_000 else { return false }
                    return data.range(of: bytes) != nil
                }
            }
        }.value
    }
    let rig = Rig()
    let recognizer = ScriptedRecognizer(atAudioEnd: [.final("hola")])
    rig.dictate(with: recognizer)
    await rig.reaches(.listening)
    for _ in 0..<5 { rig.capture.feed(AudioBuffer(samples: Array(repeating: pattern, count: 1600), sampleRate: 16000)) }
    rig.session.stop()
    await rig.reaches(.idle)
    #expect(await filesWithTheAudio().isEmpty)
    #expect(rig.capture.isRunning == false && rig.capture.stopCount >= 1)
}

private final class Seen: @unchecked Sendable {
    var takes: [DictationTake] = []
    var now = Date(timeIntervalSince1970: 1_000)
}

// The cleanup of a dictation in a box (docs/adr/0030): the model client is scripted and the clock is the rig's, which stands still.

/// A model server that answers when a test says so, through the real `CleanupRun`.
private final class ScriptedServer: TextModelClient, @unchecked Sendable {
    private let lock = NSLock()
    private var answer: Result<String, any Error>?
    private var waiting: CheckedContinuation<Void, Never>?
    private(set) var asked: [String] = []

    func models(of server: CleanupServer) async throws -> [String] { [] }

    func complete(server: CleanupServer, model: String, system: String, text: String, timeout: Duration) async throws -> String {
        lock.withLock { asked.append(text) }
        await withCheckedContinuation { continuation in
            lock.withLock {
                if answer == nil { waiting = continuation } else { continuation.resume() }
            }
        }
        return try lock.withLock { answer }!.get()
    }

    func reply(_ result: Result<String, any Error>) {
        let resumed = lock.withLock {
            answer = result
            defer { waiting = nil }
            return waiting
        }
        resumed?.resume()
    }

    var cleanup: DictationCleanup {
        { try await CleanupRun(client: self).run(server: .ollama, model: "m", prompt: "Clean it", text: $0).text }
    }
}

/// A box with "uno dos" and the caret after "uno ", which dictated "um hola" and was stopped: the session cleans.
@MainActor private func cleaning(_ server: ScriptedServer, partial: PartialText = .native) async -> (Rig, ScriptedRecognizer) {
    let rig = Rig(text: "uno dos", caret: 4)
    let recognizer = ScriptedRecognizer(partial: partial, atAudioEnd: [.final("um hola")])
    rig.dictate(with: recognizer, cleanup: server.cleanup)
    await rig.reaches(.listening)
    rig.session.stop()
    await rig.reaches(.cleaning)
    return (rig, recognizer)
}

@MainActor @Test func aDictationWithNoWordsIsNotCleaned() async {
    let server = ScriptedServer()
    let rig = Rig(text: "uno", caret: 3)
    rig.dictate(with: ScriptedRecognizer(atAudioEnd: [.final("")]), cleanup: server.cleanup)
    await rig.reaches(.listening)
    rig.session.stop()
    await rig.reaches(.idle)
    #expect(server.asked.isEmpty && rig.text == "uno")
}

@MainActor @Test func aKeyTypedInTheBoxOrLeavingItSkipsTheCleanup() async {
    let server = ScriptedServer()
    let (rig, _) = await cleaning(server)
    rig.session.stop(ownedBy: "box")
    #expect(rig.session.state == .idle && rig.text == "uno um holados")
}

@MainActor @Test func aTextThatChangedWhileItCleanedIsNeverOverwritten() async {
    let server = ScriptedServer()
    let (rig, _) = await cleaning(server)
    rig.text = "otro uno um holados"
    server.reply(.success("Hola."))
    await rig.reaches(.idle)
    #expect(rig.text == "otro uno um holados" && rig.session.failure(for: "box") == nil)
}

@MainActor @Test func anotherBoxStartingWhileItCleansSkipsTheCleanupAndStartsAtOnce() async {
    let server = ScriptedServer()
    let (rig, _) = await cleaning(server)
    let next = ScriptedRecognizer()
    rig.dictate(with: next, owner: "other")
    #expect(rig.session.state != .cleaning && rig.text == "uno um holados")
    await rig.reaches(.listening)
    #expect(rig.session.owner == "other")
}

@MainActor @Test(arguments: [true, false]) func theTakeCarriesTheAudioOnlyWhenTheSwitchWasOnAsTheDictationStarted(keepAudio: Bool) async {
    let capture = ScriptedCapture()
    let session = DictationSession(capture: capture, keepAudio: { keepAudio })
    let recognizer = ScriptedRecognizer(atAudioEnd: [.final("hola")])
    var text = ""
    session.start(
        recognizer: recognizer, model: recognizer.models[0],
        into: DictationField(owner: "box", text: { text }, caret: { text.utf16.count }, put: { new, _, _ in text = new }))
    for _ in 0..<30000 where session.state != .listening { try? await Task.sleep(for: .milliseconds(1)) }
    capture.feed(AudioBuffer(samples: [0.1, 0.2], sampleRate: 16_000))
    capture.feed(AudioBuffer(samples: [0.3], sampleRate: 16_000))
    // both buffers reached the session (and its samples) once the recognizer has heard them: it is the end of the relay
    for _ in 0..<30000 where recognizer.heard.count < 2 { try? await Task.sleep(for: .milliseconds(1)) }
    session.stop()
    for _ in 0..<30000 where session.state != .idle { try? await Task.sleep(for: .milliseconds(1)) }
    #expect(session.take?.clip == (keepAudio ? AudioClip(samples: [0.1, 0.2, 0.3], sampleRate: 16_000) : nil))
}

@MainActor private final class TimedClock { var seconds = 0.0 }

// MARK: stopping everything but one owner (the window hides or the app leaves)


@MainActor @Test func aDismissedFailureIsGoneOnlyForItsOwnBox() {
    let session = DictationSession(capture: ScriptedCapture())
    session.refuse(DictationFailure("No input device"), for: "box")
    session.dismissFailure(for: "another")
    #expect(session.failure(for: "box") != nil)
    session.dismissFailure(for: "box")
    #expect(session.failure(for: "box") == nil)
}
