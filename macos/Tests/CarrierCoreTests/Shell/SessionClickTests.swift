import Foundation
import Testing
@testable import CarrierCore

// A click on the banner of a session selects it only when it can be shown (`sessionToSelect`); a host that is gone opens the window as it was.

private let mac = ServerChoice.thisMacID
private let studio = "studio"

private func row(_ id: String, host: String) -> SessionRow {
    SessionRow(id: id, host: host, title: id, workspace: "w", agent: "a", state: .idle, updatedAt: Date(timeIntervalSince1970: 0), archived: false)
}

private func hosts(_ status: HostStatus = .connected) -> [HostLabel] { [HostLabel(id: mac, name: "This Mac"), HostLabel(id: studio, name: "Mac Studio", status: status)] }

@Test func aRegisteredHostThatListsTheSessionSelectsIt() {
    let key = SessionKey(host: studio, id: "a")
    #expect(sessionToSelect(key, hosts: hosts(), rows: [row("a", host: studio), row("b", host: mac)]) == key)
}

@Test func aRegisteredHostThatNoLongerListsTheSessionSelectsNothing() {
    let key = SessionKey(host: studio, id: "a")
    #expect(sessionToSelect(key, hosts: hosts(), rows: [row("b", host: studio)]) == nil)
    #expect(sessionToSelect(key, hosts: hosts(), rows: []) == nil)
}

@Test func aRemovedHostSelectsNothingEvenIfAStaleRowRemains() {
    let key = SessionKey(host: studio, id: "a")
    let only = [HostLabel(id: mac, name: "This Mac")]
    #expect(sessionToSelect(key, hosts: only, rows: []) == nil)
    #expect(sessionToSelect(key, hosts: only, rows: [row("a", host: studio)]) == nil)
}

@Test func aSameIdOnAnotherHostDoesNotSelectTheKey() {
    #expect(sessionToSelect(SessionKey(host: studio, id: "a"), hosts: hosts(), rows: [row("a", host: mac)]) == nil)
}

@Test func aBareLegacyIdIsThisMacs() throws {
    let key = try #require(SessionKey(stored: "a"))
    #expect(sessionToSelect(key, hosts: hosts(), rows: [row("a", host: mac)]) == SessionKey(thisMac: "a"))
    #expect(sessionToSelect(key, hosts: hosts(), rows: [row("a", host: studio)]) == nil)
}

@Test func aHostThatDoesNotAnswerButHoldsTheSessionStillSelectsIt() {
    let key = SessionKey(host: studio, id: "a")
    #expect(sessionToSelect(key, hosts: hosts(.notAnswering), rows: [row("a", host: studio)]) == key)
}

@Test func aHostThatHasNotAnsweredYetSelectsTheSessionBecauseNothingSaysItIsGone() {
    let key = SessionKey(host: studio, id: "a")
    #expect(sessionToSelect(key, hosts: hosts(.reading), rows: []) == key)
}

@Test func aHostThatDoesNotAnswerAndHoldsNoSuchRowSelectsNothing() {
    #expect(sessionToSelect(SessionKey(host: studio, id: "a"), hosts: hosts(.notAnswering), rows: []) == nil)
}
