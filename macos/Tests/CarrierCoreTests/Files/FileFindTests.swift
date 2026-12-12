import Foundation
import Testing
@testable import CarrierCore

// Find in the open file (docs/specs/file-explorer.md, story 7): the pure matches, the bar's state, and the model's copy and find against the fixture host.

private let fixtures = testPaths().fixtures.path
private let tree = "5d1f7c3a-0b6e-4a52-9a1d-3c7e8b2f4a01"

@MainActor private func explorer(of server: FixtureServer) -> FileExplorerModel {
    let client = SessionsClient(socketPath: { server.sessionsSocketPath })
    return FileExplorerModel(hosts: { _ in client }, key: SessionKey(host: ServerChoice.thisMacID, id: tree))
}

@Test func findMatchesLooksForTheWordWithoutRegardToCaseInEveryRow() {
    let lines = codeLines("let Name = name\nfunc NAME() {}\nnothing here", path: "a.swift")
    let found = findMatches("name", in: lines)
    #expect(found == [FindMatch(row: 0, start: 4, length: 4), FindMatch(row: 0, start: 11, length: 4), FindMatch(row: 1, start: 5, length: 4)])
    // the colours of the rows do not split a word: the match is in the row's text
    let rowText = lines[0].text
    #expect(rowText == "let Name = name" && found.allSatisfy { match in match.row != 0 || rowText.dropFirst(match.start).prefix(match.length).lowercased() == "name" })
}

@Test func findMatchesAreLiteralAndDoNotOverlap() {
    let lines = codeLines("a.b a+b aaaa", path: "x.txt")
    #expect(findMatches(".", in: lines).count == 1)
    #expect(findMatches("a+b", in: lines) == [FindMatch(row: 0, start: 4, length: 3)])
    #expect(findMatches("aa", in: lines).map(\.start) == [8, 10])
    #expect(findMatches("", in: lines).isEmpty)
    #expect(findMatches("zzz", in: lines).isEmpty)
}

@Test func findMatchesCountCharactersNotBytes() {
    let lines = codeLines("héllo wörld, WÖRLD 🎉 wörld", path: "x.txt")
    let found = findMatches("wörld", in: lines)
    #expect(found.map(\.start) == [6, 13, 21] && found.allSatisfy { $0.length == 5 })
}

@Test func findMatchesStopAtTheLimit() {
    let lines = codeLines(String(repeating: "e ", count: 50), path: "x.txt")
    #expect(findMatches("e", in: lines, limit: 7).count == 7)
}

@Test func findStepGoesRoundAtTheEnds() {
    #expect(findStep(0, by: -1, count: 3) == 2 && findStep(2, by: 1, count: 3) == 0 && findStep(1, by: 1, count: 3) == 2)
    #expect(findStep(0, by: 1, count: 0) == 0)
}

@MainActor @Test func theBarCountsMovesAndClosesAndAnEmptyQueryFindsNothing() {
    let find = FileFind()
    find.refresh(codeLines("one two\ntwo three\ntwo", path: "x.txt"))
    find.open()
    #expect(find.isOpen && find.matches.isEmpty && find.currentMatch == nil)
    find.query = "TWO"
    #expect(find.matches.count == 3 && find.current == 0 && find.capped == false)
    find.step(1)
    find.step(1)
    #expect(find.current == 2 && find.currentMatch?.row == 2)
    find.step(1)
    #expect(find.current == 0)
    find.step(-1)
    #expect(find.current == 2)
    // a new query starts at the first match; none is no match, not a stale one
    #expect(find.countText(locale: Locale(identifier: "en")) == "3 of 3")
    find.query = "three"
    #expect(find.matches.count == 1 && find.current == 0 && find.countText(locale: Locale(identifier: "en")) == "1 of 1")
    find.query = "nowhere"
    #expect(find.matches.isEmpty && find.currentMatch == nil && find.countText(bundle: spanish.bundle, locale: spanish.locale) == "Sin resultados")
    find.query = ""
    #expect(find.countText().isEmpty)
    find.query = "one"
    find.close()
    #expect(find.isOpen == false && find.query.isEmpty && find.matches.isEmpty)
}

@MainActor @Test func theBarKeepsItsPlaceWhenTheTextIsReadAgain() {
    let find = FileFind()
    find.refresh(codeLines("a\na\na", path: "x.txt"))
    find.query = "a"
    find.step(1)
    find.step(1)
    #expect(find.current == 2)
    find.refresh(codeLines("a\na\na\na", path: "x.txt"))
    #expect(find.matches.count == 4 && find.current == 2)
    find.refresh(codeLines("a", path: "x.txt"))
    #expect(find.matches.count == 1 && find.current == 0)
}

@MainActor @Test func findOpensOverTheTextOfTheOpenFileAndAMarkdownFileShowsItsSource() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let files = explorer(of: server)
    await files.load()
    #expect(files.openFind() == false && files.find.isOpen == false)
    await files.open("README.md")
    #expect(files.showsSource == false)
    #expect(files.openFind() && files.find.isOpen && files.showsSource)
    files.find.query = "carrier"
    #expect(files.find.matches.isEmpty == false)
    // another file starts with the bar closed
    await files.open("AGENTS.md")
    #expect(files.find.isOpen == false && files.find.query.isEmpty)
    await files.open("src/login/index.ts")
    #expect(files.openFind() && files.showsSource == false)
}

@MainActor @Test func findHasNothingToSearchInWhatIsNotDrawnAsText() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let files = explorer(of: server)
    await files.load()
    for path in ["empty.txt", "gone.md", "backup.bin", ".env.local", "docs/logo.png"] {
        await files.open(path)
        #expect(files.openFind() == false && files.copyableText == nil)
    }
    await files.goToFolder("docs")
    #expect(files.openFind() == false)
}

@MainActor @Test func copyGivesTheTextThatIsShownAndAProbableSecretOnlyOnceItWasAskedFor() async throws {
    let server = try FixtureServer(fixtures: fixtures)
    defer { server.stop() }
    let files = explorer(of: server)
    await files.load()
    await files.open("server.log")
    // cut at 1 MiB: what is drawn is what is copied
    #expect(files.file?.cut == true && files.copyableText == files.file?.text && files.copyableText?.hasPrefix("2026-12-12T09:00:00Z started") == true)
    await files.open(".env.local")
    #expect(files.copyableText == nil)
    await files.showSecret()
    #expect(files.copyableText == "API_URL=http://localhost\n")
    await files.open("README.md")
    #expect(files.copyableText?.hasPrefix("# carrier\n\nCarrier is a local orchestrator") == true)
}
