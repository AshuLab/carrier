import Foundation
import Testing
@testable import CarrierCore

@Test func startingHoldsTheThreeSwitchesAboutStartingAndStoppingCarrier() {
    let groups = page(configured: true)
    #expect(groups.map(\.title) == ["Starting and stopping", "Programs"])
    #expect(groups[0].rows == [
        EngineRow(
            id: .serverStartOnOpen, title: "Start this Mac's server when the app opens",
            detail: "The app starts the sessions service of this Mac as it opens. Turn it off and it starts when you start a session or press Start on this page"),
        EngineRow(id: .startOnOpen, title: "Start Fleet when the app opens", detail: "Fleet starts working on issues marked ready as soon as the app opens"),
        EngineRow(id: .confirmStop, title: "Ask before stopping Fleet", detail: "Only when stopping would interrupt epics that are running"),
    ])
}

@Test func withoutAConfigTheStartRowSaysItDoesNothingYetAndTheOtherIsTheSame() {
    let rows = page(configured: false)[0].rows
    #expect(rows[1].detail == "Does nothing until Fleet is set up")
    #expect(rows[0] == page(configured: true)[0].rows[0] && rows[2] == page(configured: true)[0].rows[2])
}

/// The groups as the Server page asks for them.
private func page(configured: Bool, programs: EnginePrograms = programs()) -> [EngineGroup] {
    engineGroups(configured: configured, programs: programs, bundle: english.bundle, locale: english.locale)
}

private func programs(
    carrier: String? = "/opt/homebrew/bin/carrier", source: CarrierSource? = .homebrew, hasEmbedded: Bool = false, version: String? = "1.4.2",
    node: String = "/opt/homebrew/bin/node", path: String = "/opt/homebrew/bin:/usr/bin", nodeVersion: String? = "v22.1.0", runs: Bool = true,
    read: Bool = true
) -> EnginePrograms {
    EnginePrograms(
        carrier: carrier, carrierSource: source, hasEmbedded: hasEmbedded, carrierVersion: version, setup: SetupSettings(node: node, path: path), nodeVersion: nodeVersion,
        carrierRuns: runs, versionsRead: read
    )
}

private func programRows(_ programs: EnginePrograms) -> [EngineRow] { page(configured: true, programs: programs)[1].rows }

@Test func programsSitAfterStartingAndShowWhatTheAppRunsCarrierWith() {
    let groups = page(configured: true)
    #expect(groups.map(\.title) == ["Starting and stopping", "Programs"])
    #expect(groups[1].rows.map(\.id) == [.carrier, .node, .path, .lookAgain])
    let rows = groups[1].rows
    #expect(rows[0].note == "/opt/homebrew/bin/carrier" && rows[0].detail == "From Homebrew · Version 1.4.2" && rows[0].offersDefault == nil)
    #expect(rows[1].note == "/opt/homebrew/bin/node" && rows[1].detail == "Version 22.1.0")
    #expect(rows[2].note == "/opt/homebrew/bin:/usr/bin" && rows[2].detail == "What Fleet and the sessions service run with")
    #expect(rows[3].title == "Look for the tools again")
    #expect(rows[3].detail == "Asks your shell where node and the PATH are. Use it after installing a tool while the app was open")
}

@Test func aCarrierTheAppDoesNotFindSaysNotFoundInPlaceOfAPath() {
    let row = programRows(programs(carrier: nil, source: nil, version: nil))[0]
    #expect(row.note == "Not found" && row.detail.isEmpty && row.offersDefault == nil)
}

@Test func aScriptTheyChoseIsTheirOwnAndOffersTheHomebrewOne() {
    let row = programRows(programs(carrier: "/Users/me/carrier/src/terminal/cli/main.ts", source: .own))[0]
    #expect(row.note == "/Users/me/carrier/src/terminal/cli/main.ts")
    #expect(row.detail == "Your own carrier · Version 1.4.2")
    #expect(row.offersDefault == .homebrew)
}

@Test func theEngineInsideTheAppSaysSoAndAnOwnOneOffersGoingBackToIt() {
    let inside = programRows(programs(carrier: "/Applications/Carrier.app/Contents/Resources/engine/dist/terminal/cli/main.js", source: .embedded, hasEmbedded: true))[0]
    #expect(inside.detail == "Inside this app · Version 1.4.2" && inside.offersDefault == nil)
    let own = programRows(programs(carrier: "/work/main.ts", source: .own, hasEmbedded: true))[0]
    #expect(own.offersDefault == .embedded)
}

@Test func aNodeOlderThanTheEngineRunsOnSaysSoAndANewerOneDoesNot() {
    #expect(programRows(programs(nodeVersion: "v20.11.0"))[1].problem == "Carrier needs Node.js 22 or newer")
    #expect(programRows(programs(nodeVersion: "v22.0.0"))[1].problem == nil)
    #expect(programRows(programs(nodeVersion: "garbage"))[1].problem == nil)
}

@Test func aNodeTheShellDidNotFindSaysNotFound() {
    let row = programRows(programs(node: "", nodeVersion: nil))[1]
    #expect(row.note == "Not found" && row.detail.isEmpty)
}

@Test func withNoPathYetTheRowSaysSoAndShowsTheSystemOneTheEngineStartsFrom() {
    let row = programRows(programs(node: "", path: "", nodeVersion: nil))[2]
    #expect(row.detail == "Not found yet, so Fleet and the sessions service start from the system’s")
    #expect(row.note == "/usr/bin:/bin:/usr/sbin:/sbin:" + homebrewBin)
}

@Test func whileTheVersionsAreReadBothRowsSaySoAndHaveNoProblem() {
    let rows = programRows(programs(version: nil, nodeVersion: nil, read: false))
    #expect(rows[0].detail == "From Homebrew · Reading version…" && rows[0].problem == nil)
    #expect(rows[1].detail == "Reading version…" && rows[1].problem == nil)
    #expect(programRows(programs(source: .own, version: nil, read: false))[0].detail == "Your own carrier · Reading version…")
}

@Test func aProgramThatDidNotAnswerItsVersionIsAProblem() {
    let rows = programRows(programs(version: nil, nodeVersion: nil))
    #expect(rows[0].problem == "Did not answer “carrier --version”")
    #expect(rows[1].problem == "Did not answer “node --version”" && rows[1].note == "/opt/homebrew/bin/node")
}

@Test func aCarrierThatIsNotThereAnyMoreKeepsItsPathAndSaysNothingRunsThere() {
    let row = programRows(programs(carrier: "/Users/me/gone/carrier", source: .own, version: nil, runs: false))[0]
    #expect(row.note == "/Users/me/gone/carrier" && row.problem == "Nothing runs at this path" && row.offersDefault == .homebrew)
}

@Test func aScriptWithNoNodeIsNotAskedItsVersionSoItHasNoProblemOfItsOwn() {
    let row = programRows(programs(carrier: "/Users/me/carrier/main.ts", source: .own, version: nil, node: "", nodeVersion: nil))[0]
    #expect(row.detail == "Your own carrier" && row.problem == nil)
}

@Test func theIdentityChoiceListsTheDefaultFirstThenTheProfiles() throws {
    let identity = EngineIdentity(config: settings(#"{"profiles":{"zed":{"kind":"gh"},"bot":{"kind":"gh"}},"orchestratorProfile":"gone"}"#))
    #expect(EngineIdentity.options(identity, bundle: english.bundle, locale: english.locale).map(\.title) == ["Default", "bot", "zed", "gone"])
    #expect(EngineIdentity.options(identity, bundle: english.bundle, locale: english.locale).map(\.value) == [nil, "bot", "zed", "gone"])
    #expect(EngineIdentity.options(nil, bundle: english.bundle, locale: english.locale).map(\.title) == ["Default"])
}

@Test func theDefaultIdentityReadsInSpanish() {
    #expect(EngineIdentity.options(nil, bundle: spanish.bundle, locale: spanish.locale).map(\.title) == ["Predeterminada"])
}
