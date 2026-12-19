import Foundation
import Testing
@testable import CarrierCore

@Test func aSessionsPeekHasItsWholeTitleItsLastMessageAndWhereItWorks() {
    let now = Date(timeIntervalSince1970: 1_000_000)
    let row = SessionRow(
        id: "s1", title: "A title that the row would cut", workspace: "carrier", agent: "claude", state: .idle,
        updatedAt: now.addingTimeInterval(-7200), branch: "carrier/void-corsair-pylon", branchFrom: "origin/main", folder: "/srv/wt/void-corsair-pylon",
        lastMessage: "Done: the pill has room now.", turns: 3, reportsActivity: true
    )
    let card = sessionPeek(row, now: now, bundle: english.bundle, locale: english.locale)
    #expect(card.title == "A title that the row would cut" && card.name == "carrier" && card.subtitle == "Idle")
    #expect(card.lastMessage == "Done: the pill has room now.")
    #expect(card.facts.map(\.label) == ["Where", "Branch", "Folder", "Agent", "Turns"])
    // a worktree says whose it is, the branch it was cut from, and its folder by name with the whole path under it
    #expect(card.facts.map(\.value) == ["Worktree of carrier", "carrier/void-corsair-pylon", "void-corsair-pylon", "claude", "3"])
    #expect(card.facts.map(\.detail) == [nil, "cut from origin/main", "/srv/wt/void-corsair-pylon", nil, nil])
    // a long branch or folder is drawn on one line and an agent as its account, so each fact says what it is
    #expect(card.facts.map(\.kind) == [.text, .branch, .path, .agent, .text])
    #expect(card.timeline == "updated 2 hours ago")
}


// the peek copies the row's scratch flag, which the card's tile reads
@Test func aScratchSessionsPeekCarriesTheFlagOfItsRow() {
    let now = Date(timeIntervalSince1970: 1_000_000)
    let scratch = SessionRow(id: "s1", title: "Review", workspace: "Scratch", agent: "claude", state: .idle, updatedAt: now, scratch: true)
    let project = SessionRow(id: "s2", title: "Review", workspace: "Scratch", agent: "claude", state: .idle, updatedAt: now)
    #expect(sessionPeek(scratch, now: now, bundle: english.bundle, locale: english.locale).scratch)
    #expect(sessionPeek(project, now: now, bundle: english.bundle, locale: english.locale).scratch == false)
}

// the peek's Where fact is the row's place, as the sidebar's and the Sessions page's second line read it (#2063: it said "Base folder" for a scratch session)
@Test func aScratchSessionsPeekSaysItsFolderIsTheScratchOneAndNotTheBaseFolder() {
    let now = Date(timeIntervalSince1970: 1_000_000)
    let scratch = SessionRow(id: "s1", title: "Review", workspace: "Scratch", agent: "claude", state: .idle, updatedAt: now, folder: "/c/sessions/scratch/a1", scratch: true)
    let project = SessionRow(id: "s2", title: "Review", workspace: "api", agent: "claude", state: .idle, updatedAt: now, folder: "/w/api")
    let say = { (row: SessionRow) in sessionPeek(row, now: now, bundle: english.bundle, locale: english.locale).facts.first { $0.label == "Where" }?.value }
    #expect(say(scratch) == "Scratch folder" && say(project) == "Base folder")
    #expect(scratch.place == .scratchFolder && project.place == .baseFolder)
    // the Spanish words are the same row's
    #expect(scratch.place.folderWords(bundle: spanish.bundle, locale: spanish.locale) == "Carpeta del borrador")
}
