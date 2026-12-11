import CarrierCore
import Foundation
import Testing

@MainActor @Suite struct PromptDraftsTests {
    private let suite = "PromptDraftsTests-\(UUID().uuidString)"
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).standardizedFileURL.path

    private func store() -> PromptDrafts { PromptDrafts(defaults: UserDefaults(suiteName: suite)!, carrierFolder: folder) }

    private func clean() {
        UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(atPath: folder)
    }

    private func attached(_ name: String) throws -> AttachedFile {
        let original = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + name)
        try Data("x".utf8).write(to: original)
        return attachedCopy(of: original, carrierFolder: folder)
    }

    @Test func aDraftSurvivesTheAppAndComesBackWhole() throws {
        defer { clean() }
        let file = try attached("shot.png")
        let content = BoxContent(text: "look at this", pastes: ["a long paste"], files: [file])
        #expect(store().save(content, origin: "A session"))

        let later = store()
        let draft = try #require(later.all.first)
        #expect(draft.origin == "A session")
        #expect(draft.preview == "look at this")
        // out of the folder the host sweeps
        #expect(draft.files.first?.path.hasPrefix(folder + "/chat/drafts/") == true)
        #expect(FileManager.default.fileExists(atPath: file.path) == false)

        #expect(later.take(draft.id) == content)
        #expect(FileManager.default.fileExists(atPath: file.path))
        #expect(store().all.isEmpty)
    }

    @Test func nothingToSaveMakesNoDraft() {
        defer { clean() }
        #expect(store().save(BoxContent(text: "  \n"), origin: "") == false)
        #expect(store().all.isEmpty)
    }

    @Test func deletingADraftRemovesItsFiles() throws {
        defer { clean() }
        let drafts = store()
        drafts.save(BoxContent(files: [try attached("a.txt")]), origin: "")
        drafts.save(BoxContent(text: "newest"), origin: "")
        #expect(drafts.all.map(\.text) == ["newest", ""])

        let older = drafts.all[1]
        drafts.delete(older.id)
        #expect(FileManager.default.fileExists(atPath: older.files[0].path) == false)
        #expect(store().all.map(\.text) == ["newest"])
    }
}
