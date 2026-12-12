import Foundation
import Testing
@testable import CarrierCore

// The terminal source tells what a program asked for in a pane; the text is the program's, so it is cleaned, and a pane that repeats is told once a second.

private let owner = TerminalOwner.terminal(UUID())
private let pane = UUID()

private func input(_ body: String, title: String = "", name: String = "zsh", pane: UUID = pane, owner: TerminalOwner = owner) -> TerminalNoticeInput {
    TerminalNoticeInput(owner: owner, pane: pane, name: name, notice: TerminalNotice(title: title, body: body, at: Date(timeIntervalSince1970: 0)))
}

private func source(_ clock: TestClock = TestClock(), language: (bundle: Bundle, locale: Locale) = (english.bundle, english.locale)) -> TerminalNotificationSource {
    TerminalNotificationSource(now: { clock.now }, bundle: language.bundle, locale: language.locale)
}

@Test func aNoticeWithATitleIsToldWithItAndOpensOnItsPane() {
    let due = source().observe(input("tests passed", title: "Build")).events
    #expect(due == [AppNotification(.terminalNotice, title: "Build", body: "tests passed", subject: .terminal(owner: owner, pane: pane))])
}

@Test func aNoticeWithoutATitleTakesTheNameOfThePane_AndWithoutAName_TheWordTerminal() {
    #expect(source().observe(input("Build done", name: "api")).events.map(\.title) == ["api"])
    #expect(source().observe(input("Build done", name: "")).events.map(\.title) == ["Terminal"])
    #expect(source(language: (spanish.bundle, spanish.locale)).observe(input("listo", name: " ")).events.map(\.title) == ["Terminal"])
}

@Test func aNoticeWithNoTextSaysNothing() {
    #expect(source().observe(input("")).events.isEmpty)
    #expect(source().observe(input("  \u{7} \n ", title: "\t")).events.isEmpty)
}

@Test func theTextOfAProgramIsOneCleanLineOfBoundedLength() {
    let due = source().observe(input("line one\u{1b}[31m\nline\ttwo\u{7}", title: "T\u{0}itle")).events
    #expect(due.map(\.title) == ["T itle"])
    #expect(due.map(\.body) == ["line one [31m line two"])
    let long = source().observe(input(String(repeating: "x", count: 5_000), title: String(repeating: "t", count: 500))).events[0]
    #expect(long.title.count == TerminalNotificationSource.titleLimit && long.title.hasSuffix("…"))
    #expect(long.body.count == TerminalNotificationSource.bodyLimit && long.body.hasSuffix("…"))
}

@Test func aPaneThatAsksAgainWithinASecondIsToldOnce_AndAnotherPaneIsNot() {
    let clock = TestClock()
    let terminal = source(clock)
    #expect(terminal.observe(input("a")).events.count == 1)
    clock.now = clock.now.addingTimeInterval(0.5)
    #expect(terminal.observe(input("b")).events.isEmpty)
    #expect(terminal.observe(input("c", pane: UUID())).events.count == 1)
    clock.now = clock.now.addingTimeInterval(0.6)
    #expect(terminal.observe(input("d")).events.map(\.body) == ["d"])
}

@Test func aTerminalNoticeNeitherWaitsNorRemindsNorCountsInTheBadge() {
    #expect(source().observe(input("a")).waiting.isEmpty)
    #expect(NotificationKind.terminalNotice.reminds == false)
}

@Test func aSessionOrAnEpicTerminalIsToldToo() {
    let session = TerminalOwner.session(SessionKey(thisMac: "s1"))
    #expect(source().observe(input("done", owner: session)).events.map(\.subject) == [.terminal(owner: session, pane: pane)])
}
