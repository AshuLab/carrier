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
        let content = BoxContent(text: "look at this\n" + pastedBlock("a long paste"), files: [file])
        #expect(store().save(content, origin: "A session"))

        let later = store()
        let draft = try #require(later.all.first)
        #expect(draft.origin == "A session")
        #expect(draft.preview.hasPrefix("look at this"))
        #expect(draft.preview.contains("```") == false)
        // out of the folder the host sweeps
        let held = try #require(draft.files.first?.path)
        #expect(held.hasPrefix(folder + "/app/state/drafts/"))
        #expect(FileManager.default.fileExists(atPath: file.path) == false)

        let back = try #require(later.take(draft.id))
        #expect(back.text == content.text)
        let returned = try #require(back.files.first)
        #expect(returned.name == "\(file.name)")
        #expect(returned.source == file.source)
        #expect(returned.problem == nil)
        #expect(returned.path.hasPrefix(folder + "/chat/pending/"))
        #expect(FileManager.default.fileExists(atPath: returned.path))
        #expect(FileManager.default.fileExists(atPath: held) == false)
        #expect(store().all.isEmpty)
    }

    @Test func theTagsOfADraftComeBackWithItAndOnlyThoseItsTextStillNames() throws {
        defer { clean() }
        let session = MessageReference.session("aaaa1", token: "@Fix the bug")
        let agent = MessageReference.agent("diego", token: "@diego", model: "opus")
        let gone = MessageReference.agent("work", token: "@work")
        #expect(store().save(BoxContent(text: "@diego read @Fix the bug", references: [session, agent, gone]), origin: ""))
        let later = store()
        let draft = try #require(later.all.first)
        #expect(Set(try #require(draft.references)) == [session, agent])
        #expect(try #require(later.take(draft.id)).references.count == 2)
        // a draft with no tag keeps none
        #expect(store().save(BoxContent(text: "plain"), origin: ""))
        #expect(store().all.first?.references == nil)
    }

    @Test func filesThatAreLinesOfTheTextAreKeptToo() throws {
        defer { clean() }
        let file = try attached("shot.png")
        // a queued message taken back to edit, with what was typed after it
        let text = messageWithAttachments("retry this", files: [file]) + "\nand this"
        let drafts = store()
        #expect(drafts.save(BoxContent(text: text), origin: ""))

        let draft = try #require(drafts.all.first)
        #expect(draft.text == "retry this\nand this")
        #expect(draft.files.count == 1)
        #expect(draft.files.first?.path.hasPrefix(folder + "/app/state/drafts/") == true)
    }

    @Test func aBlockThatNamesAFileThatIsNotThereStaysAsText() {
        defer { clean() }
        let text = "like this:\n\nAttached files:\n- /nowhere/at/all.png"
        let drafts = store()
        drafts.save(BoxContent(text: text), origin: "")
        #expect(drafts.all.first?.text == text)
    }

    @Test func aFileTheBoxDoesNotOwnStaysWhereItIs() throws {
        defer { clean() }
        // as a recalled message brings it: its path alone, which a queued or sent message also names
        let recalled = attachedFile(at: URL(fileURLWithPath: try attached("a.txt").path), carrierFolder: folder)
        let drafts = store()
        drafts.save(BoxContent(files: [recalled]), origin: "")

        #expect(FileManager.default.fileExists(atPath: recalled.path))
        #expect(drafts.all.first?.files.first?.path.hasPrefix(folder + "/app/state/drafts/") == true)
    }

    private func sweep(_ file: AttachedFile) throws {
        try FileManager.default.removeItem(at: URL(fileURLWithPath: file.path).deletingLastPathComponent())
    }

    @Test func aCopyTheHostSweptIsMadeAgainBeforeItIsSaved() throws {
        defer { clean() }
        let file = try attached("a.txt")
        try sweep(file)
        let drafts = store()
        #expect(drafts.save(BoxContent(files: [file]), origin: ""))
        let held = try #require(drafts.all.first?.files.first?.path)
        #expect(held.hasPrefix(folder + "/app/state/drafts/"))
        #expect(FileManager.default.fileExists(atPath: held))
    }

    @Test func aFileThatIsGoneForGoodSavesNothing() throws {
        defer { clean() }
        let file = try attached("a.txt")
        try sweep(file)
        try FileManager.default.removeItem(atPath: try #require(file.source))
        #expect(store().save(BoxContent(text: "see this", files: [file]), origin: "") == false)
        #expect(store().all.isEmpty)
    }

    @Test func aDraftWhoseOriginalIsGoneCanStillBeHadAfterASweep() throws {
        defer { clean() }
        let file = try attached("shot.png")
        try FileManager.default.removeItem(atPath: try #require(file.source))
        let drafts = store()
        drafts.save(BoxContent(files: [file]), origin: "")
        let draft = try #require(drafts.all.first)
        let back = try #require(drafts.take(draft.id)?.files.first)
        try sweep(back)
        let again = try #require(refreshedCopies([back], carrierFolder: folder).first)
        #expect(again.problem == nil)
        #expect(FileManager.default.fileExists(atPath: again.path))
    }

    @Test func theFilesThatAreThereAreKeptWhenAnotherLineOfTheBlockIsNot() throws {
        defer { clean() }
        let file = try attached("shot.png")
        let text = messageWithAttachments("retry", files: [file]) + "\n- /api/users returns 500"
        let drafts = store()
        drafts.save(BoxContent(text: text), origin: "")
        #expect(drafts.all.first?.files.count == 1)
        #expect(drafts.all.first?.text == "retry\n\nAttached files:\n- /api/users returns 500")
    }

    @Test func attachmentLinesInsideAPastedTextAreLeftThere() throws {
        defer { clean() }
        let file = try attached("a.txt")
        let text = "look\n" + pastedBlock(messageWithAttachments("a log", files: [file]))
        let drafts = store()
        drafts.save(BoxContent(text: text), origin: "")
        #expect(drafts.all.first?.text == text)
        #expect(drafts.all.first?.files.isEmpty == true)
    }

    @Test func aDraftWhoseCopyWasDeletedTakesTheOriginalAgain() throws {
        defer { clean() }
        let drafts = store()
        drafts.save(BoxContent(files: [try attached("a.txt")]), origin: "")
        try FileManager.default.removeItem(atPath: folder + "/app/state/drafts")
        let draft = try #require(drafts.all.first)
        let back = try #require(drafts.take(draft.id)?.files.first)
        #expect(back.problem == nil)
        #expect(FileManager.default.fileExists(atPath: back.path))
    }

    @Test func aListThatCannotBeReadIsPutAside() throws {
        defer { clean() }
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.set(Data("nope".utf8), forKey: PromptDrafts.key)
        #expect(store().all.isEmpty)
        #expect(defaults.data(forKey: PromptDrafts.unreadableKey) == Data("nope".utf8))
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
