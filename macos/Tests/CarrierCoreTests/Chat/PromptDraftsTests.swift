import CarrierCore
import Foundation
import Testing

@MainActor @Suite struct PromptDraftsTests {
    private let suite = "PromptDraftsTests-\(UUID().uuidString)"
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).standardizedFileURL.path

    private func store() -> PromptDrafts { PromptDrafts(defaults: UserDefaults(suiteName: suite)!, carrierFolder: folder) }

    /// Outside the system's temporary folder, where the person's own files are.
    private let outside = "/tmp/prompt-drafts-\(UUID().uuidString)"

    private func clean() {
        UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(atPath: folder)
        try? FileManager.default.removeItem(atPath: outside)
    }

    /// A file of the person's, outside the system's temporary folder, so a draft leaves it where it is.
    private func theirs(_ name: String) throws -> AttachedFile {
        try FileManager.default.createDirectory(atPath: outside, withIntermediateDirectories: true)
        let path = outside + "/" + name
        try Data("x".utf8).write(to: URL(fileURLWithPath: path))
        return attachedFile(at: URL(fileURLWithPath: path), carrierFolder: self.folder)
    }

    /// A file in a temporary place, as the one of a picture dragged in as data: a draft copies it.
    private func temporary(_ name: String) throws -> AttachedFile {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + name).path
        try Data("x".utf8).write(to: URL(fileURLWithPath: path))
        var file = attachedFile(at: URL(fileURLWithPath: path), carrierFolder: folder)
        file.source = path
        return file
    }

    /// A copy of Carrier's own, in the sessions service's pending folder.
    private func pending(_ name: String) throws -> AttachedFile {
        let folder = CarrierPlaces(folder: folder).sessionsPending + "/\(UUID().uuidString)"
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        try Data("x".utf8).write(to: URL(fileURLWithPath: folder + "/" + name))
        return attachedFile(at: URL(fileURLWithPath: folder + "/" + name), carrierFolder: self.folder)
    }

    @Test func aDraftSurvivesTheAppAndComesBackWhole() throws {
        defer { clean() }
        let file = try temporary("shot.png")
        let content = BoxContent(text: "look at this\n" + pastedBlock("a long paste"), files: [file])
        #expect(store().save(content, origin: "A session"))

        let later = store()
        let draft = try #require(later.all.first)
        #expect(draft.origin == "A session")
        #expect(draft.preview.hasPrefix("look at this"))
        #expect(draft.preview.contains("```") == false)
        // a temporary file is kept as a copy of the draft's own
        let held = try #require(draft.files.first?.path)
        #expect(held.hasPrefix(folder + "/app/state/drafts/") && held.hasSuffix("shot.png"))

        let back = try #require(later.take(draft.id))
        #expect(back.content.text == content.text)
        let returned = try #require(back.content.files.first)
        #expect(returned.path == held && returned.problem == nil)
        #expect(FileManager.default.fileExists(atPath: held))
        // once the box has uploaded it, the drafts' copy goes
        back.release()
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
        #expect(try #require(later.take(draft.id)).content.references.count == 2)
        // a draft with no tag keeps none
        #expect(store().save(BoxContent(text: "plain"), origin: ""))
        #expect(store().all.first?.references == nil)
    }

    @Test func filesThatAreLinesOfTheTextAreKeptToo() throws {
        defer { clean() }
        let file = try pending("shot.png")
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

    @Test func aFileOfThePersonStaysWhereItIsAndIsNeverDeleted() throws {
        defer { clean() }
        let file = try theirs("a.txt")
        let drafts = store()
        #expect(drafts.save(BoxContent(files: [file]), origin: ""))
        #expect(drafts.all.first?.files.first?.path == file.path)

        let draft = try #require(drafts.all.first)
        let back = try #require(drafts.take(draft.id))
        back.release()
        drafts.delete(draft.id)
        #expect(FileManager.default.fileExists(atPath: file.path))
    }

    @Test func aFileOnlyAHostHasOrOneThatIsGoneSavesNothing() throws {
        defer { clean() }
        var onHost = AttachedFile(path: "/sessions/pending/1/a.txt", kind: .other)
        onHost.onHost = true
        #expect(store().save(BoxContent(text: "see this", files: [onHost]), origin: "") == false)
        let gone = try temporary("a.txt")
        try FileManager.default.removeItem(atPath: gone.path)
        #expect(store().save(BoxContent(text: "see this", files: [gone]), origin: "") == false)
        #expect(store().all.isEmpty)
    }

    @Test func theFileTheBoxHeldAfterItsUploadIsKeptFromWhereItCameFrom() throws {
        defer { clean() }
        // an uploaded chip names the host's path, and the original is `source`
        var uploaded = try theirs("a.txt")
        let original = uploaded.path
        uploaded.source = original
        uploaded.path = "/h/sessions/pending/1/a.txt"
        uploaded.onHost = true
        let drafts = store()
        #expect(drafts.save(BoxContent(files: [uploaded]), origin: ""))
        #expect(drafts.all.first?.files.first?.path == original)
    }

    @Test func theFilesThatAreThereAreKeptWhenAnotherLineOfTheBlockIsNot() throws {
        defer { clean() }
        let file = try pending("shot.png")
        let text = messageWithAttachments("retry", files: [file]) + "\n- /api/users returns 500"
        let drafts = store()
        drafts.save(BoxContent(text: text), origin: "")
        #expect(drafts.all.first?.files.count == 1)
        #expect(drafts.all.first?.text == "retry\n\nAttached files:\n- /api/users returns 500")
    }

    @Test func attachmentLinesInsideAPastedTextAreLeftThere() throws {
        defer { clean() }
        let file = try pending("a.txt")
        let text = "look\n" + pastedBlock(messageWithAttachments("a log", files: [file]))
        let drafts = store()
        drafts.save(BoxContent(text: text), origin: "")
        #expect(drafts.all.first?.text == text)
        #expect(drafts.all.first?.files.isEmpty == true)
    }

    @Test func aDraftWhoseCopyWasDeletedComesBackWithTheFileMissing() throws {
        defer { clean() }
        let drafts = store()
        drafts.save(BoxContent(files: [try temporary("a.txt")]), origin: "")
        try FileManager.default.removeItem(atPath: folder + "/app/state/drafts")
        let draft = try #require(drafts.all.first)
        let back = try #require(drafts.take(draft.id)?.content.files.first)
        #expect(back.problem == .missing)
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
        drafts.save(BoxContent(files: [try temporary("a.txt")]), origin: "")
        drafts.save(BoxContent(text: "newest"), origin: "")
        #expect(drafts.all.map(\.text) == ["newest", ""])

        let older = drafts.all[1]
        drafts.delete(older.id)
        #expect(FileManager.default.fileExists(atPath: older.files[0].path) == false)
        #expect(store().all.map(\.text) == ["newest"])
    }
}
