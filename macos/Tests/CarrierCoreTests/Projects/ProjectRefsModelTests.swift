import Foundation
import Testing
@testable import CarrierCore

// The model of a project's worktrees and branches against the fixture host: it lists, checks what is on screen, removes and counts.

private let fixtures = testPaths().fixtures.path

@MainActor private func opened(_ scope: RefCategory) async throws -> (model: ProjectRefsModel, server: FixtureServer) {
    let server = try FixtureServer(fixtures: fixtures)
    let folder = server.home + "/projects/carrier"
    let host = SessionsClient(socketPath: { server.sessionsSocketPath })
    let figure = try await host.listProjectDisk([folder], refresh: .stale).projects.first
    let model = ProjectRefsModel(folder: folder, host: host, figure: { figure }, measure: {}, bundle: english.bundle, locale: english.locale, pause: { _ in })
    model.enter()
    await model.load(scope)
    return (model, server)
}

private let trees = "/Users/dev/.carrier/sessions/worktrees/AshuLab/carrier/"

@MainActor @Test func aScreenListsThenSaysWhatEachHoldsAndARemovedFolderLeavesTheTotalAndItsBranchBehind() async throws {
    let (model, server) = try await opened(.sessions)
    defer { server.stop() }
    #expect(model.rows(.sessions).allSatisfy { $0.check != nil })
    let row = try #require(model.rows(.sessions).first { $0.id == "w:" + trees + "raynor" })
    let before = try #require(model.total()), size = try #require(model.bytes(trees + "raynor"))

    model.remove(refQuestion(row, defaultBranch: "main").answers[0], scope: .sessions, refs: [row])
    await model.settled()

    #expect(model.jobs.isEmpty && model.total() == before - size && model.freedTotal == size && size > 0)
    let branches = model.rows(.sessions).map(\.id)
    #expect(branches.contains(row.id) == false && branches.contains("b:ci/stable-mtimes-for-the-build-cache"))
}

@MainActor @Test func checkAgainKeepsWhatEachHoldsOnShowUntilTheHostAnswersAnew() async throws {
    let (model, server) = try await opened(.other)
    let before = model.rows(.other)
    server.stop()
    await model.checkAgain(.other)
    #expect(model.rows(.other) == before && model.checkFailed)
}

@MainActor @Test func aRemovalTheHostRefusesStaysOnItsRowWithTheWordsOfWhy() async throws {
    let (model, server) = try await opened(.other)
    defer { server.stop() }
    let row = try #require(model.rows(.other).first { $0.id == "w:/Users/dev/work/carrier-spike" })
    model.remove(refQuestion(row, defaultBranch: "main").answers[0], scope: .other, refs: [row])
    await model.settled()
    guard case .failed(let why)? = model.jobs[row.id]?.phase else { Issue.record("the job failed"); return }
    #expect(why.isEmpty == false && model.rows(.other).contains { $0.id == row.id } && model.freedTotal == 0)
}

@MainActor @Test func manyPickedAreCheckedBeforeTheQuestionAndGoWithOneReportAtTheEnd() async throws {
    let (model, server) = try await opened(.other)
    defer { server.stop() }
    // all that can be picked, the ones past the first page included
    model.pickAll(.other)
    let picked = model.picked.count
    #expect(picked > ProjectRefsModel.page)
    let question = try #require(await model.askPicked())
    let sound = try #require(question.answers.first)
    #expect(question.answers.count == 2 && sound.removals.count < picked)

    model.remove(sound, scope: .other)
    #expect(model.bulk?.quiet == true && model.bulk?.total == sound.removals.count)
    await model.settled()

    #expect(model.bulk?.running == false && model.bulk?.done == sound.removals.count && model.bulk?.failed == 0 && model.toast != nil)
    #expect(Set(sound.removals.map(\.id)).isDisjoint(with: model.rows(.other).map(\.id)))
}
