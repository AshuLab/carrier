import Foundation
import Testing
@testable import CarrierCore

// The page of a project of another host is read-only (docs/adr/server/0080): this Mac's server owns its `projects.json`, and so does each other host.

@Test func theProjectsOfThisMacCanBeChangedFromItsPage() {
    let writes = ProjectPageWrites(hostIsHere: true, hostName: "This Mac")
    #expect(writes == .allowed && writes.canChange)
    #expect(writes.reason(bundle: english.bundle, locale: english.locale) == nil)
}

@Test func aProjectOfAnotherHostIsReadOnlyAndTheReasonNamesTheHost() {
    let writes = ProjectPageWrites(hostIsHere: false, hostName: "Build box")
    #expect(writes == .readOnly(host: "Build box") && writes.canChange == false)
    #expect(writes.reason(bundle: english.bundle, locale: english.locale) == "This project is on Build box. Change it on that host.")
    #expect(writes.reason(bundle: spanish.bundle, locale: spanish.locale) == "Este proyecto está en Build box. Cámbialo en ese host.")
}

