import CarrierCore
import Foundation
import Testing
@testable import Carrier

/// Deleting one model frees its files and its marks, those of every language too, and touches no other.
@Test func aCallModelIsDeletedByItself() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: "call-models-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    for file in ["vad/a", "kokoro/a", "kokoro-82m-coreml/ANE/a", "models/argmaxinc/a", "models/Qwen/a", "ready-kokoroes", "ready-kokoroen", "ready-qwen"] {
        let url = root.appending(path: file)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(count: 5_000).write(to: url)
    }
    let left = { try Set(FileManager.default.contentsOfDirectory(atPath: root.path)) }
    #expect(CallVoiceModel.kokoro.bytes(in: root) >= 10_000)
    try CallVoiceModel.kokoro.delete(in: root)
    #expect(try left() == ["vad", "models", "ready-qwen"])
    #expect(CallVoiceModel.kokoro.exists(in: root) == false && CallVoiceModel.kokoro.bytes(in: root) == 0)
    try CallVoiceModel.kokoro.delete(in: root) // nothing left of it: no error
    try CallVoiceModel.qwen.delete(in: root)
    #expect(try left() == ["vad"])
}

/// Supertonic downloads into the audio core's folder, so nothing may have made the one of the marks.
@MainActor @Test func theMarkOfAVoiceMakesItsFolder() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: "call-marks-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let mark = root.appending(path: "call-models/ready-carrier.supertonic-3")
    for took in [2.5, 3.0] {
        try CallModels.write(took, of: .supertonic, to: mark)
        #expect(try String(contentsOf: mark, encoding: .utf8) == String(format: "%.1f", took))
    }
}

/// Only the marks that say a model is whole are needed: Supertonic is asked of the audio core.
@MainActor @Test func aMarkThatCannotBeWrittenDoesNotLoseSupertonic() throws {
    let file = FileManager.default.temporaryDirectory.appending(path: "call-marks-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: file) }
    try Data().write(to: file) // a file where the folder goes
    let mark = file.appending(path: "ready")
    try CallModels.write(1, of: .supertonic, to: mark)
    #expect(throws: (any Error).self) { try CallModels.write(1, of: .kokoro, to: mark) }
}

/// The recognizer a call downloaded for itself becomes dictation's, whole, and is not kept twice when dictation has one.
@Test func theOldEarsOfACallBecomeDictations() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: "call-ears-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let (old, new) = (root.appending(path: "old"), root.appending(path: "new"))
    func has(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }
    func download(marked: Bool) throws {
        try FileManager.default.createDirectory(at: old.appending(path: "parakeet-ultra"), withIntermediateDirectories: true)
        try Data("w".utf8).write(to: old.appending(path: "parakeet-ultra/weights"))
        if marked { try Data().write(to: old.appending(path: "ready-ears")) }
    }
    let folder = ModelStore.folder(in: new, for: hearingModels[0])
    let weights = FluidAudioRecognizer.files(try #require(FluidAudioRecognizer.engine(of: hearingModels[0])), in: folder).appending(path: "weights")
    try shareOldEars(from: old, to: new) // nothing to move
    try download(marked: false) // half downloaded
    try shareOldEars(from: old, to: new)
    #expect(has(old.appending(path: "parakeet-ultra")) == false && has(folder) == false)
    for _ in 0..<2 {
        try download(marked: true)
        try shareOldEars(from: old, to: new)
        #expect(has(weights) && has(folder.appending(path: ModelStore.marker)))
        #expect(try FileManager.default.contentsOfDirectory(atPath: old.path).isEmpty)
    }
}

@MainActor @Test func theTablesOfACallSayWhatCanBeChosenAndDeleted() {
    let ids = hearingModels.map(\.id)
    #expect(ids == ["fluidaudio.parakeet-ultra", "fluidaudio.parakeet-tdt-v3", "carrier.parakeet-ultra", "carrier.parakeet-tdt-v3"])
    // dictation's own stays, whoever chose it; any other can go, the one of the call too
    let rows = callEarRows(state: { _ in .downloaded }, chosen: ids[0], dictations: ids[1], busy: false)
    #expect(rows.map(\.radio) == [true, false, false, false] && rows.map(\.action) == [.delete, .none, .delete, .delete])
    #expect(callEarRows(state: { _ in .downloaded }, chosen: ids[0], dictations: nil, busy: true).allSatisfy { $0.action == .none })
    #expect(callEarRows(state: { _ in .notDownloaded }, chosen: ids[0], dictations: nil, busy: true).allSatisfy { $0.action == .download && $0.radio == nil })

    // one on disk that does not load says why, and only while it is the one in use
    let damaged = callEarRows(state: { _ in .downloaded }, chosen: ids[0], dictations: ids[0], busy: false, failure: { _ in "damaged" })
    #expect(damaged.map(\.action) == [.failed(cause: "damaged"), .delete, .delete, .delete])

    let absent = callVoiceRow(.qwen, state: .absent, chosen: true, deletes: false, language: .es)
    #expect(absent.radio == nil && absent.action == .download && absent.size == "1.0 GB")
    #expect(callVoiceRow(.kokoro, state: .absent, chosen: true, deletes: true, language: .fr, onDisk: true).radio == true)
    #expect(callVoiceRow(.kokoro, state: .onDisk, chosen: true, deletes: true, language: .es).action == .delete)
    #expect(callVoiceRow(.kokoro, state: .failed("no disk"), chosen: true, deletes: false, language: .es).action == .failed(cause: "no disk"))
}
