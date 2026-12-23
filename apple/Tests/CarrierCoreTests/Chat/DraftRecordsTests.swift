import Foundation
import Testing
@testable import CarrierCore

@Test func sessionDraftPreviewUsesFirstNonEmptyLineOrAttachmentCount() {
    let textDraft = SessionDraftRecord(text: "\n  Fix sidebar hover  \nSecond line", updatedAt: 1000)
    #expect(textDraft.isEmpty == false)
    #expect(textDraft.preview() == "Fix sidebar hover")

    let fileOnly = SessionDraftRecord(
        text: "   ",
        files: [DraftAttachmentRecord(id: "a1", name: "shot.png", path: "/tmp/shot.png", size: 42)],
        updatedAt: 2000
    )
    #expect(fileOnly.isEmpty == false)
    #expect(fileOnly.preview(bundle: english.bundle, locale: english.locale) == "1 attachment")
    #expect(fileOnly.preview(bundle: spanish.bundle, locale: spanish.locale) == "1 archivo adjunto")

    let empty = SessionDraftRecord(text: " \n ", updatedAt: 3000)
    #expect(empty.isEmpty == true)
}

@Test func newSessionDraftRowFormatsTitleAndWorkspace() {
    let record = NewSessionDraftRecord(
        id: "d1",
        text: "Investigate Safari flicker\nMore detail",
        plan: NewSessionDraftPlanRecord(workspaceKind: .folder, folder: "/Users/me/carrier", worktree: true, branch: "feat/drafts", agent: "claude"),
        updatedAt: 5000
    )
    let row = NewSessionDraftRow(host: ServerChoice.thisMacID, record: record)
    #expect(row.title() == "Investigate Safari flicker")
    #expect(row.workspaceLabel() == "carrier")
    #expect(row.branch == "feat/drafts")
    #expect(row.agent == "claude")
    #expect(row.scratch == false)
}

@Test func listReplyDecodesNewDraftsAndDefaultsToEmptyForOlderServers() throws {
    let withDrafts = """
    {
      "sessions": [],
      "newDrafts": [
        {
          "id": "nd1",
          "text": "Hello draft",
          "plan": { "workspaceKind": "scratch", "agent": "claude" },
          "updatedAt": 1234
        }
      ]
    }
    """
    let decoded = try JSONDecoder().decode(SessionsListReply.self, from: Data(withDrafts.utf8))
    #expect(decoded.newDrafts.count == 1)
    #expect(decoded.newDrafts[0].id == "nd1")
    #expect(decoded.newDrafts[0].plan.workspaceKind == .scratch)

    let olderServer = """
    { "sessions": [] }
    """
    let fallback = try JSONDecoder().decode(SessionsListReply.self, from: Data(olderServer.utf8))
    #expect(fallback.newDrafts.isEmpty)
}

@MainActor @Test func answeringAQuestionDoesNotTouchTheDraftOfTheServer() {
    let chat = ConversationModel(hosts: { _ in nil }, key: SessionKey(thisMac: "9b8c7d6e-5f4a-4b3c-8d2e-1f0a9b8c7d07"), memory: .none)
    chat.answerDrafts["p"] = ApprovalAnswer()
    #expect(chat.draftDirty == false)
    chat.draft = "typed"
    #expect(chat.draftDirty)
}
