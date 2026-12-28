import Foundation
import Testing
@testable import CarrierCore

private struct File: Decodable {
    struct State: Decodable {
        var name: String
        var active: PanelEpic?
        var done: PanelSnapshot.DoneEpic?
        var finished: PanelSnapshot.FinishedEpic?
        var reply: EpicReply?
    }
    var now: Int
    var epics: [State]
}

private let file = try! JSONDecoder().decode(File.self, from: Data(contentsOf: testPaths().fixtures.appendingPathComponent("timeline-epics.json")))

private func panel(_ name: String, off: Bool = false, _ texts: (bundle: Bundle, locale: Locale) = (english.bundle, english.locale), _ change: (inout File.State) -> Void = { _ in }) throws -> EpicPanel {
    var state = try #require(file.epics.first { $0.name == name })
    change(&state)
    let subject: EpicSubject = try state.active.map { .active($0) } ?? state.done.map { .finished($0) } ?? .ended(#require(state.finished))
    return epicPanel(subject, reply: state.reply, off: off, now: file.now, time: TimeFormat(style: .relative, hours: .h24, timeZone: TimeZone(identifier: "UTC")!), bundle: texts.bundle, locale: texts.locale)
}

@Test func thePanelSaysWhatFailsOnThePullRequestAndWhatWasLeftUnresolved() throws {
    let shown = try panel("fix")
    #expect(shown.state == "draft" && shown.line == nil)
    #expect(shown.pullRequest.map(\.title) == ["3 checks fail", "Has conflicts", "Changed files"])
    #expect(shown.pullRequest.map(\.mark) == [.bad, .bad, nil])
    #expect(shown.pullRequest[0].detail == "Tests on Linux, Bundle (arm64) and 1 more")
    #expect(shown.pullRequest.map(\.url) == ["https://github.com/acme/web/pull/2260/checks", nil, "https://github.com/acme/web/pull/2260/files"])
    // the resolved one is out, the Markdown marks too
    #expect(shown.comments.map(\.title) == ["CSV dates carry no time zone", "Rename this"])
    #expect(shown.comments.map(\.detail) == ["src/export.ts:42 · acme-reviewer (bot)", "src/old.ts · acme-reviewer (bot)"])
    #expect(shown.read?.hasPrefix("Read from GitHub · ") == true)
}

@Test func eachStateOfTheChecksAndOfTheConflictsHasItsRow() throws {
    func rows(_ checks: EpicReply.Checks?, merge: String = "CLEAN", state: String? = "open", _ texts: (bundle: Bundle, locale: Locale) = (english.bundle, english.locale)) throws -> [EpicPanel.Row] {
        try panel("fix", texts) {
            $0.reply?.pr?.checks = checks
            $0.reply?.pr?.mergeState = merge
            $0.reply?.pr?.state = state
        }.pullRequest
    }
    #expect(try rows(.init(passing: 1, failing: 0, pending: 0)).map(\.title) == ["1 check passes", "No conflicts", "Changed files"])
    #expect(try rows(.init(passing: 1, failing: 0, pending: 2), merge: "UNKNOWN").map(\.mark) == [.running, .waiting, nil])
    #expect(try rows(nil)[0].title == "No checks" && rows(nil)[0].url == nil)
    #expect(try rows(nil, state: "merged").map(\.title) == ["No checks", "Changed files"])
    let es = (spanish.bundle, spanish.locale)
    #expect(try rows(.init(passing: 8, failing: 0, pending: 0), es).map(\.title) == ["8 checks pasan", "Sin conflictos", "Archivos cambiados"])
    #expect(try rows(.init(passing: 8, failing: 1, pending: 0), merge: "DIRTY", es).map(\.title).prefix(2) == ["1 check falla", "Tiene conflictos"])
    #expect(try rows(.init(passing: 8, failing: 0, pending: 1), merge: "UNKNOWN", es).map(\.title).prefix(2) == ["1 check en curso", "Buscando conflictos"])
}

@Test func beforeThePullRequestThePanelSaysWhenItOpensAndWhichSlicesAreUnderWay() throws {
    let shown = try panel("con")
    let slices = try #require(shown.slices)
    #expect(shown.state == "not yet" && shown.pullRequest.isEmpty && shown.comments.isEmpty)
    #expect(shown.line == "Opens when the \(slices.total) slices are done.")
    #expect(slices.rows.isEmpty == false && slices.rows.allSatisfy { $0.mark == .running && $0.url?.hasPrefix("https://github.com/acme/") == true })
    // stopped, nothing is being built
    #expect(try panel("con", off: true).slices?.rows.allSatisfy { $0.mark == .waiting && $0.detail?.contains("·") == false } == true)
    #expect(try panel("fix", off: true) { $0.reply?.pr?.checks = .init(passing: 1, failing: 0, pending: 1) }.pullRequest[0].mark == .waiting)
    let single = try panel("single", (spanish.bundle, spanish.locale))
    #expect(single.slices == nil && single.line == "Se abre cuando termine la construcción." && single.state == "todavía no")
}

@Test func aPullRequestNotReadYetAndAnEpicThatEndedSayOnlyWhatIsKnown() throws {
    let unread = try panel("fix") { $0.reply?.pr = nil }
    #expect(unread.state == nil && unread.line == "Not read from GitHub yet.")
    let merged = try panel("merged") { $0.reply?.pr?.readAt = 1_799_999_992_000 }
    #expect(merged.state == "merged" && merged.read != nil && merged.pullRequest.contains { $0.title == "No conflicts" } == false)
    let none = try panel("cancelled") {
        $0.reply = nil
        $0.finished?.prNumber = nil
    }
    #expect(none.line == "It has no pull request." && none.read == nil)
}

@Test func anOlderEngineGivesTheRowsItCan() throws {
    let shown = try panel("fix") {
        $0.reply?.pr?.failing = nil
        $0.reply?.pr?.files = nil
        $0.reply?.pr?.state = nil
        $0.reply?.pr?.readAt = nil
        $0.reply?.threads = nil
    }
    #expect(shown.pullRequest.map(\.title) == ["3 checks fail", "Has conflicts"] && shown.pullRequest[0].detail == nil)
    #expect(shown.comments.isEmpty && shown.state == "draft")
}
