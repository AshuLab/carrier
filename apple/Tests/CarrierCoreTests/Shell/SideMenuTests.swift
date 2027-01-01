import CoreGraphics
import Foundation
import Testing

@testable import CarrierCore

@Test func aDragIsTheMenusOnlyFromTheEdgeWhileItIsClosedAndAnywhereWhileItIsOpen() {
    let right = CGVector(dx: 300, dy: 20), left = CGVector(dx: -300, dy: 20), down = CGVector(dx: 40, dy: 300)
    #expect(sideMenuTakesDrag(open: false, canOpen: true, x: 10, velocity: right))
    #expect(sideMenuTakesDrag(open: false, canOpen: true, x: 80, velocity: right) == false, "a row's own swipe")
    #expect(sideMenuTakesDrag(open: false, canOpen: true, x: 10, velocity: left) == false)
    #expect(sideMenuTakesDrag(open: false, canOpen: true, x: 10, velocity: down) == false, "a scroll")
    #expect(sideMenuTakesDrag(open: false, canOpen: false, x: 10, velocity: right) == false, "a pushed page goes back")
    #expect(sideMenuTakesDrag(open: true, canOpen: false, x: 350, velocity: left))
    #expect(sideMenuTakesDrag(open: true, canOpen: true, x: 100, velocity: down) == false)
}

@Test func aDragSettlesByWhereItIsAndHowFastItGoes() {
    #expect(sideMenuEndsOpen(progress: 0.6, velocity: 0))
    #expect(sideMenuEndsOpen(progress: 0.4, velocity: 0) == false)
    #expect(sideMenuEndsOpen(progress: 0.2, velocity: 3), "a quick flick")
    #expect(sideMenuEndsOpen(progress: 0.8, velocity: -3) == false)
}

@Test func theMenuSaysHowManyHostsAreConnectedAndWhatEachIsDoing() {
    let up = ServerStanding.connected(version: "1"), now = Date(timeIntervalSince1970: 1_800_000_000)
    #expect(sideMenuHostsLine([up], bundle: english.bundle, locale: english.locale) == "1 host connected")
    #expect(sideMenuHostsLine([up, up], bundle: spanish.bundle, locale: spanish.locale) == "2 servidores conectados")
    #expect(sideMenuHostsLine([up, .needsToken], bundle: english.bundle, locale: english.locale) == "1 of 2 connected")
    func row(_ id: String, host: String = "a", state: SessionState = .working, archived: Bool = false) -> SessionRow {
        SessionRow(id: id, host: host, title: id, workspace: "w", agent: "claude", state: state, updatedAt: now, archived: archived)
    }
    let rows = [row("one"), row("two"), row("idle", state: .idle), row("other", host: "b"), row("archived", archived: true)]
    func line(_ standing: ServerStanding, _ host: String, epics: Int = 0) -> String { sideMenuHostLine(standing, host: host, sessions: rows, epics: epics, now: now, bundle: english.bundle, locale: english.locale) }
    #expect(line(up, "a") == "2 sessions working")
    #expect(line(up, "b") == "1 session working")
    #expect(line(up, "c") == "Nothing running")
    #expect(line(up, "b", epics: 2) == "1 session working · 2 epics running")
    #expect(line(up, "c", epics: 1) == "1 epic running")
    #expect(line(.needsToken, "a", epics: 1) == "Needs a token")
    #expect(line(.needsToken, "a") == "Needs a token")
}
