import Foundation
import Testing

@testable import CarrierCore

/// A core that holds what it downloads as the real one does: a folder with `complete`, and the detector's.
private struct FakeHost: HostedModels {
    let root: URL

    func folder(for model: SpeechModel) -> URL { root.appending(path: AudioCatalog.coreID(model)) }
    func isThere(_ model: SpeechModel) -> Bool { AudioCatalog.isThere(AudioCatalog.coreID(model), hears: true, in: root) }

    func download(_ model: SpeechModel, progress: @MainActor @Sendable (Double) -> Void) async throws {
        for folder in [folder(for: model), root.appending(path: "silero-vad")] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data(count: 10).write(to: folder.appending(path: "complete"))
        }
    }

    func delete(_ model: SpeechModel) async throws { try FileManager.default.removeItem(at: folder(for: model)) }
}

@MainActor @Test func theStoreLeavesTheCoresModelsToTheCore() async throws {
    let temporary = FileManager.default.temporaryDirectory.appending(path: "carrier-hosted-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: temporary) }
    let (own, core) = (temporary.appending(path: "app"), temporary.appending(path: "core"))
    let model = AudioCatalog.hearing[0]
    let store = ModelStore(root: own, models: { AudioCatalog.hearing }, downloader: FixtureModelDownloader(), inUse: { nil }, hosted: FakeHost(root: core))
    #expect(store.state(of: model) == .notDownloaded)
    store.download(model.id)
    await store.finished(model.id)
    #expect(store.state(of: model) == .downloaded)
    #expect(store.usedBytes == 20)
    #expect(FileManager.default.fileExists(atPath: own.path) == false)
    #expect(store.delete(model.id))
    while store.state(of: model) == .downloaded { await Task.yield() }
}

@Test func theCoresRefusalsReadAsTheTableSaysThem() {
    #expect(AudioModelHost.failure(Refusal(code: "audio.noSpace", text: "")) == .noSpace)
    #expect(AudioModelHost.failure(Refusal(code: "audio.downloadFailed", params: ["detail": "404"], text: "")) == .other("404"))
}
