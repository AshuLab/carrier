import Foundation
import Testing
@testable import CarrierCore

private actor Sleeps {
    var asked: [Duration] = []
    func add(_ duration: Duration) { asked.append(duration) }
}

/// Waits for `condition` as long as it takes up to five seconds, so a slow machine only makes a test slower, never wrong: a fixed sleep that a loaded runner overruns is how these tests failed.
@MainActor private func eventually(_ condition: @MainActor () async -> Bool) async -> Bool {
    for _ in 0..<3000 {
        if await condition() { return true }
        try? await Task.sleep(for: .milliseconds(10))
    }
    return false
}

private func row(_ id: String, _ title: String) -> SessionRow {
    SessionRow(id: id, title: title, workspace: "w", agent: "claude", state: .idle, updatedAt: Date())
}

@MainActor @Test func aSessionAlreadyWaitingIsLeftAlone() async {
    let titles = TitleRegeneration(minimum: .milliseconds(1), keeps: .seconds(10), sleep: { _ in })
    var inner: String?? = nil
    _ = await titles.regenerate(SessionKey(thisMac: "a"), showing: "Old title") {
        inner = await titles.regenerate(SessionKey(thisMac: "a"), showing: "Old title") { ("again", nil) }
        return ("first", nil)
    }
    #expect(inner == .some(nil) && titles.title(of: row("a", "Old")) == "first")
}

@MainActor @Test func theTitleWaitsForTheSessionOfItsHostWhenTwoHostsShareAnId() async {
    let titles = TitleRegeneration(minimum: .milliseconds(1), keeps: .seconds(10), sleep: { _ in })
    var other = row("a", "Elsewhere")
    other.host = "casa"
    var during: [String] = []
    _ = await titles.regenerate(SessionKey(thisMac: "a"), showing: "Old title") {
        during = [titles.title(of: row("a", "Old title")), titles.title(of: other)]
        return ("New", nil)
    }
    #expect(during == ["Old title", "Elsewhere"], "only This Mac's session is waiting")
    #expect(titles.title(of: row("a", "Old")) == "New" && titles.title(of: other) == "Elsewhere")
}
