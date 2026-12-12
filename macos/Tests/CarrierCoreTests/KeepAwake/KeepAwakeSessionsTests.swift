import Foundation
import Testing

@testable import CarrierCore

// Whose work keeps This Mac awake (docs/macos/keep-awake.md): only This Mac's own sessions, never another host's, whichever server is in use.

private let remote = "5C1B1E2E-0000-4000-8000-000000000001"
private let otherRemote = "5C1B1E2E-0000-4000-8000-000000000002"

private func row(_ id: String, _ state: SessionState, host: String) -> SessionRow {
    SessionRow(id: id, host: host, title: id, workspace: "w", agent: "a", state: state, updatedAt: Date(timeIntervalSince1970: 1_000_000))
}

private func change(_ host: String, _ rows: [SessionRow], stale: Bool = false) -> HostSessions {
    HostSessions(host: host, reach: stale ? .unreachable : .connected(version: nil), read: true, stale: stale, active: rows)
}

@Test func aSessionWorkingOnARemoteHostDoesNotHoldThisMacAndSaysNothing() {
    #expect(keepAwakeWorking(for: change(remote, [row("a", .working, host: remote), row("b", .working, host: remote)])) == nil)
    #expect(keepAwakeWorking(for: change(otherRemote, [])) == nil)
}

@Test func thisMacsWorkingSessionsAreCountedWhateverServerIsInUse() {
    // the decision does not read the server in use: This Mac's change counts the same whether a remote host or This Mac is the one in use
    let here = [row("a", .working, host: ServerChoice.thisMacID), row("b", .idle, host: ServerChoice.thisMacID), row("c", .waiting, host: ServerChoice.thisMacID), row("d", .working, host: ServerChoice.thisMacID)]
    #expect(keepAwakeWorking(for: change(ServerChoice.thisMacID, here)) == 2)
    #expect(keepAwakeWorking(for: change(ServerChoice.thisMacID, [])) == 0)
}

@Test func aRemoteHostThatDoesNotAnswerChangesNothingAndThisMacThatDoesNotAnswerCountsAsNothingWorking() {
    #expect(keepAwakeWorking(for: change(remote, [row("a", .working, host: remote)], stale: true)) == nil)
    #expect(keepAwakeWorking(for: change(ServerChoice.thisMacID, [row("a", .working, host: ServerChoice.thisMacID)], stale: true)) == 0)
}

@Test func hostsThatHoldTheSameSessionIdDoNotInterfere() {
    // the same id, working on a remote host and idle here: the remote one counts for nobody and This Mac's stays at none
    #expect(keepAwakeWorking(for: change(remote, [row("same", .working, host: remote)])) == nil)
    #expect(keepAwakeWorking(for: change(ServerChoice.thisMacID, [row("same", .idle, host: ServerChoice.thisMacID)])) == 0)
    // and the reverse: working here, idle there
    #expect(keepAwakeWorking(for: change(ServerChoice.thisMacID, [row("same", .working, host: ServerChoice.thisMacID)])) == 1)
    #expect(keepAwakeWorking(for: change(remote, [row("same", .idle, host: remote)])) == nil)
}
