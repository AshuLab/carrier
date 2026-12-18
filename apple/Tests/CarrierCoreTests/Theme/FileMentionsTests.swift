import Testing
@testable import CarrierCore

@Test func aFileNamedInTheTextIsFoundWithoutItsLineOrTheFullStop() {
    let text = "See src/chat/sessions.ts:1457, README.md and LICENSE, then macos/Package.swift."
    #expect(fileMentions(in: text).map(\.path) == ["src/chat/sessions.ts", "README.md", "LICENSE", "macos/Package.swift"])
}

@Test func codeThatLooksLikeAFileIsNotOne() {
    #expect(fileMentions(in: "await res.json() on self.lock with process.env, Node.js 0.28.0, e.g. AccountMark and the license").isEmpty)
}

