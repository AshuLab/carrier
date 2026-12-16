import Foundation
import Testing
@testable import CarrierCore

private func row(_ id: String, _ state: SessionState = .idle, at seconds: Double, asleep: Bool = false) -> SessionRow {
    SessionRow(id: id, title: id, workspace: "w", agent: "a", state: state, updatedAt: Date(timeIntervalSince1970: seconds), asleep: asleep)
}

@Test func markingASessionSeenClearsItAndTheGoneAreForgotten() {
    var seen = SessionSeen()
    var rows = [row("a", at: 100), row("gone", at: 100)]
    _ = seen.apply(to: &rows, viewing: nil)
    rows = [row("a", at: 200)]
    seen.markSeen(SessionKey(thisMac: "a"), in: rows)
    _ = seen.apply(to: &rows, viewing: nil)
    #expect(rows[0].unread == false)
    let defaults = UserDefaults(suiteName: "seen-\(UUID().uuidString)")!
    seen.store(in: defaults)
    #expect(SessionSeen.stored(in: defaults) == seen)
}

