import Foundation
import Testing
@testable import Carrier

/// Deleting one model frees its files and its marks, those of every language too, and touches no other.
@Test func aCallModelIsDeletedByItself() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: "call-models-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    for file in ["parakeet-ultra/a", "vad/a", "kokoro/a", "kokoro-82m-coreml/ANE/a", "models/argmaxinc/a", "models/Qwen/a", "ready-ears", "ready-kokoroes", "ready-kokoroen", "ready-qwen"] {
        let url = root.appending(path: file)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(count: 5_000).write(to: url)
    }
    let left = { try Set(FileManager.default.contentsOfDirectory(atPath: root.path)) }
    #expect(CallModelPart.voice(.kokoro).bytes(in: root) >= 10_000)
    try CallModelPart.voice(.kokoro).delete(in: root)
    #expect(try left() == ["parakeet-ultra", "vad", "models", "ready-ears", "ready-qwen"])
    #expect(CallModelPart.voice(.kokoro).exists(in: root) == false && CallModelPart.voice(.kokoro).bytes(in: root) == 0)
    try CallModelPart.voice(.kokoro).delete(in: root) // nothing left of it: no error
    try CallModelPart.ears.delete(in: root)
    #expect(try left() == ["models", "ready-qwen"])
    try CallModelPart.voice(.qwen).delete(in: root)
    #expect(try left().isEmpty)
}
