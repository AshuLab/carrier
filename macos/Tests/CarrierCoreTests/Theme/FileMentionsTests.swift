import Testing
@testable import CarrierCore

@Test func aFileNamedInTheTextIsFoundWithoutItsLineOrTheFullStop() {
    let text = "See src/chat/sessions.ts:1457, README.md and LICENSE, then macos/Package.swift."
    #expect(fileMentions(in: text).map(\.path) == ["src/chat/sessions.ts", "README.md", "LICENSE", "macos/Package.swift"])
}

@Test func aFileNamedWithItsLineAsksTheHostForTheNameAsItWasWritten() {
    let text = "See src/a.ts:42, src/b.ts:3:7, `src/c.ts:9-12`, docs/d.md. and e.md:5."
    #expect(fileMentions(in: text).map(\.name) == ["src/a.ts:42", "src/b.ts:3:7", "src/c.ts:9-12", "docs/d.md", "e.md:5"])
    #expect(fileMentions(in: "src/c.ts:9-12", whole: true).map(\.name) == ["src/c.ts:9-12"])
}

@Test func codeThatLooksLikeAFileIsNotOne() {
    #expect(fileMentions(in: "await res.json() on self.lock with process.env, Node.js 0.28.0, e.g. AccountMark and the license").isEmpty)
}

@Test func aCodeSpanCountsOnlyWhenItIsAFileAndNothingElse() {
    #expect(fileMentions(in: "src/a.ts:3-9", whole: true).map(\.path) == ["src/a.ts"])
    #expect(fileMentions(in: "node src/a.ts", whole: true).isEmpty)
}

@Test func aBareNameThatIsAlsoAWebDomainIsNotMadeALink() {
    guard case .line(let text) = markdownBlocks("Read README.md, build.sh and run-pty.py.").first else {
        Issue.record()
        return
    }
    #expect(text.runs.allSatisfy { $0.link == nil })
}
