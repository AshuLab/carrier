import Foundation
import Testing
@testable import CarrierCore

@Test func startingHoldsTheServerStartupAndFleetStartingSwitchesApart() {
    #expect(serverStartOnOpenRow(bundle: english.bundle, locale: english.locale) == EngineRow(
        id: .serverStartOnOpen, title: "Start this Mac's server when the app opens",
        detail: "The app starts the sessions service of this Mac as it opens. Turn it off and it starts when you start a session or press Start on this page"))
    #expect(fleetStartingRows(configured: true, bundle: english.bundle, locale: english.locale) == [
        EngineRow(id: .startOnOpen, title: "Start Fleet when the app opens", detail: "Fleet starts working on issues marked ready as soon as the app opens"),
        EngineRow(id: .confirmStop, title: "Ask before stopping Fleet", detail: "Only when stopping would interrupt epics that are running"),
    ])
}

@Test func withoutAConfigTheStartRowSaysItDoesNothingYetAndTheOtherIsTheSame() {
    let rows = fleetStartingRows(configured: false, bundle: english.bundle, locale: english.locale)
    #expect(rows[0].detail == "Does nothing until Fleet is set up")
    #expect(rows[1] == fleetStartingRows(configured: true, bundle: english.bundle, locale: english.locale)[1])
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

private func rows(_ programs: EnginePrograms) -> [EngineRow] { programRows(programs, bundle: english.bundle, locale: english.locale) }

@Test func programsShowCarrierNodeAndPathWithTheirDetails() {
    let items = rows(programs())
    #expect(items.map(\.id) == [.carrier, .node, .path])
    #expect(items[0].note == "/opt/homebrew/bin/carrier" && items[0].detail == "From Homebrew · Version 1.4.2" && items[0].offersDefault == nil)
    #expect(items[1].note == "/opt/homebrew/bin/node" && items[1].detail == "Version 22.1.0")
    #expect(items[2].note == "/opt/homebrew/bin:/usr/bin" && items[2].detail == "What Fleet and the sessions service run with")
}

@Test func programsSummaryShowsToolsAndFlagsMissingOrTooOldRequirements() {
    let ready = [
        OnboardingToolRow(id: .node, status: .ready(OnboardingToolDetail(path: "/usr/local/bin/node", version: "26.12.0"))),
        OnboardingToolRow(id: .git, status: .ready(OnboardingToolDetail(path: "/usr/bin/git", version: "2.47.1"))),
        OnboardingToolRow(id: .gh, status: .notSignedIn),
    ]
    let ok = serverProgramsRowSummary(carrier: "/usr/local/bin/carrier", carrierRuns: true, carrierVersion: "0.32.0", tools: ready, bundle: english.bundle, locale: english.locale)
    #expect(ok.needsAttention == false && ok.detail == "carrier 0.32.0 · Node.js 26.12.0 · git 2.47.1 · gh")
    let oldNode = [
        OnboardingToolRow(id: .node, status: .tooOld(version: "20.11.0")),
        OnboardingToolRow(id: .git, status: .ready(OnboardingToolDetail(path: "/usr/bin/git", version: "2.47.1"))),
        OnboardingToolRow(id: .gh, status: .missing),
    ]
    let warn = serverProgramsRowSummary(carrier: "/usr/local/bin/carrier", carrierRuns: true, carrierVersion: "0.32.0", tools: oldNode, bundle: english.bundle, locale: english.locale)
    #expect(warn.needsAttention == true)
}

@Test func aCarrierTheAppDoesNotFindSaysNotFoundInPlaceOfAPath() {
    let row = rows(programs(carrier: nil, source: nil, version: nil))[0]
    #expect(row.note == "Not found" && row.detail.isEmpty && row.offersDefault == nil)
}

@Test func aScriptTheyChoseIsTheirOwnAndOffersTheHomebrewOne() {
    let row = rows(programs(carrier: "/Users/me/carrier/src/terminal/cli/main.ts", source: .own))[0]
    #expect(row.note == "/Users/me/carrier/src/terminal/cli/main.ts")
    #expect(row.detail == "Your own carrier · Version 1.4.2")
    #expect(row.offersDefault == .homebrew)
}

@Test func theEngineInsideTheAppSaysSoAndAnOwnOneOffersGoingBackToIt() {
    let inside = rows(programs(carrier: "/Applications/Carrier.app/Contents/Resources/engine/dist/terminal/cli/main.js", source: .embedded, hasEmbedded: true))[0]
    #expect(inside.detail == "Inside this app · Version 1.4.2" && inside.offersDefault == nil)
    let own = rows(programs(carrier: "/work/main.ts", source: .own, hasEmbedded: true))[0]
    #expect(own.offersDefault == .embedded)
}

@Test func aNodeOlderThanTheEngineRunsOnSaysSoAndANewerOneDoesNot() {
    #expect(rows(programs(nodeVersion: "v20.11.0"))[1].problem == "Carrier needs Node.js 22 or newer")
    #expect(rows(programs(nodeVersion: "v22.0.0"))[1].problem == nil)
    #expect(rows(programs(nodeVersion: "garbage"))[1].problem == nil)
}

@Test func aNodeTheShellDidNotFindSaysNotFound() {
    let row = rows(programs(node: "", nodeVersion: nil))[1]
    #expect(row.note == "Not found" && row.detail.isEmpty)
}

@Test func withNoPathYetTheRowSaysSoAndShowsTheSystemOneTheEngineStartsFrom() {
    let row = rows(programs(node: "", path: "", nodeVersion: nil))[2]
    #expect(row.detail == "Not found yet, so Fleet and the sessions service start from the system’s")
    #expect(row.note == "/usr/bin:/bin:/usr/sbin:/sbin:" + homebrewBin)
}

@Test func whileTheVersionsAreReadBothRowsSaySoAndHaveNoProblem() {
    let items = rows(programs(version: nil, nodeVersion: nil, read: false))
    #expect(items[0].detail == "From Homebrew · Reading version…" && items[0].problem == nil)
    #expect(items[1].detail == "Reading version…" && items[1].problem == nil)
    #expect(rows(programs(source: .own, version: nil, read: false))[0].detail == "Your own carrier · Reading version…")
}

@Test func aProgramThatDidNotAnswerItsVersionIsAProblem() {
    let items = rows(programs(version: nil, nodeVersion: nil))
    #expect(items[0].problem == "Did not answer “carrier --version”")
    #expect(items[1].problem == "Did not answer “node --version”" && items[1].note == "/opt/homebrew/bin/node")
}

@Test func aCarrierThatIsNotThereAnyMoreKeepsItsPathAndSaysNothingRunsThere() {
    let row = rows(programs(carrier: "/Users/me/gone/carrier", source: .own, version: nil, runs: false))[0]
    #expect(row.note == "/Users/me/gone/carrier" && row.problem == "Nothing runs at this path" && row.offersDefault == .homebrew)
}

@Test func aScriptWithNoNodeIsNotAskedItsVersionSoItHasNoProblemOfItsOwn() {
    let row = rows(programs(carrier: "/Users/me/carrier/main.ts", source: .own, version: nil, node: "", nodeVersion: nil))[0]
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
