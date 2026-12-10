import Foundation
import Testing
@testable import CarrierCore

@Test func startingHoldsTheThreeSwitchesAboutStartingAndStoppingCarrier() {
    let groups = page(configured: true)
    #expect(groups.map(\.title) == ["Starting and stopping", "Programs", "GitHub identity", "Files"])
    #expect(groups[0].rows == [
        EngineRow(
            id: .serverStartOnOpen, title: "Start this Mac's server when the app opens",
            detail: "The app starts the sessions service of this Mac as it opens. Turn it off and it starts when you start a session or press Start on this page"),
        EngineRow(id: .startOnOpen, title: "Start Carrier when the app opens", detail: "Carrier starts working on ready epics as soon as the app opens"),
        EngineRow(id: .confirmStop, title: "Ask before stopping Carrier", detail: "Only when stopping would interrupt epics that are running"),
    ])
}

@Test func withoutAConfigTheStartRowSaysItDoesNothingYetAndTheOtherIsTheSame() {
    let rows = page(configured: false)[0].rows
    #expect(rows[1].detail == "Does nothing until the engine is configured")
    #expect(rows[0] == page(configured: true)[0].rows[0] && rows[2] == page(configured: true)[0].rows[2])
}

/// The page as the view asks for it; the path of every Files row exists unless `exists` says otherwise.
private func page(
    configured: Bool, programs: EnginePrograms = programs(), identity: EngineIdentity? = nil, folder: String = "/h/.carrier",
    exists: @escaping (String) -> Bool = { _ in true }
) -> [EngineGroup] {
    engineGroups(configured: configured, programs: programs, identity: identity, folder: folder, home: "/h", exists: exists, bundle: english.bundle, locale: english.locale)
}

private func identityRow(_ json: String) -> EngineRow {
    page(configured: true, identity: EngineIdentity(config: settings(json)))[2].rows[0]
}

@Test func theIdentityRowListsTheDeclaredProfilesAndHasNoProblem() throws {
    let json = #"{"profiles":{"zed":{"kind":"gh"},"bot":{"kind":"gh"}},"orchestratorProfile":"bot"}"#
    let row = identityRow(json)
    #expect(row.id == .orchestratorProfile && row.title == "Carrier acts on GitHub as")
    #expect(row.detail == "Reads issues and PRs and changes labels. Default is the author's identity" && row.problem == nil)
    #expect(EngineIdentity(config: settings(json)).choices == ["bot", "zed"])
}

@Test func withoutADeclaredProfileTheChoiceIsTheDefaultAlone() throws {
    #expect(identityRow("{}").problem == nil)
    #expect(EngineIdentity(config: settings("{}")).choices.isEmpty)
}

@Test func aProfileTheFileNamesButDoesNotDeclareIsKeptOnTheListAndShownAsAProblem() throws {
    let json = #"{"profiles":{"bot":{"kind":"gh"}},"orchestratorProfile":"gone"}"#
    #expect(identityRow(json).problem == "“gone” is not in profiles; it is kept until you pick another")
    #expect(EngineIdentity(config: settings(json)).choices == ["bot", "gone"])
}

@Test func aHostThatDoesNotAnswerHasNoIdentityAndTheRowSaysWhy() {
    let missing = page(configured: false)[2].rows[0]
    #expect(missing.detail == "Available once the engine is configured" && missing.problem == nil)
    let unreadable = page(configured: true, identity: nil)[2].rows[0]
    #expect(unreadable.problem == "engine.json in the Carrier folder could not be read or is not a JSON object")
}

private func files(exists: @escaping (String) -> Bool, folder: String = "/h/.carrier") -> [EngineRow] {
    page(configured: true, folder: folder, exists: exists)[3].rows
}

@Test func filesShowThreeRowsWithTheirPathsInThePersonsWordsAndTheButtonEachOneHas() {
    let rows = files(exists: { _ in true })
    #expect(rows.map(\.title) == ["Carrier folder", "Logs", "Start log"])
    #expect(rows[2].detail == "What the app saw the last time it started Carrier")
    #expect(rows.map { $0.file?.shown } == ["~/.carrier", "~/.carrier/engine/logs", "~/.carrier/engine/logs/app-start.log"])
    #expect(rows.map { $0.file?.path } == ["/h/.carrier", "/h/.carrier/engine/logs", "/h/.carrier/engine/logs/app-start.log"])
    #expect(rows.map { $0.file?.buttonTitle(bundle: english.bundle, locale: english.locale) } == ["Reveal", "Reveal", "Open"])
    #expect(rows.allSatisfy { $0.file?.exists == true })
}

@Test func aFileThatDoesNotExistYetHasItsButtonDisabledAndSaysSo() {
    let rows = files(exists: { $0 == "/h/.carrier" })
    #expect(rows.map { $0.file?.exists } == [true, false, false])
    #expect(rows.map { $0.file?.buttonTitle(bundle: english.bundle, locale: english.locale) } == ["Reveal", "Not created yet", "Not created yet"])
}

@Test func aCarrierFolderOutsideTheHomeFolderIsShownWhole() {
    #expect(files(exists: { _ in false }, folder: "/data/carrier").map { $0.file?.shown } == ["/data/carrier", "/data/carrier/engine/logs", "/data/carrier/engine/logs/app-start.log"])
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
    #expect(groups.map(\.title) == ["Starting and stopping", "Programs", "GitHub identity", "Files"])
    #expect(groups[1].rows.map(\.id) == [.carrier, .node, .path, .lookAgain])
    let rows = groups[1].rows
    #expect(rows[0].note == "/opt/homebrew/bin/carrier" && rows[0].detail == "From Homebrew · Version 1.4.2" && rows[0].offersDefault == nil)
    #expect(rows[1].note == "/opt/homebrew/bin/node" && rows[1].detail == "Version 22.1.0")
    #expect(rows[2].note == "/opt/homebrew/bin:/usr/bin" && rows[2].detail == "What the engine and the sessions service run with")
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
    #expect(row.detail == "Not found yet, so the engine and the sessions service start from the system's")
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

@Test func aRefusedIdentitySaveIsTheProblemOfItsRow() {
    let json = #"{"profiles":{"bot":{"kind":"gh"}},"orchestratorProfile":"gone"}"#
    let groups = engineGroups(
        configured: true, programs: programs(), identity: EngineIdentity(config: settings(json)), identityFailure: "The config file could not be read.",
        folder: "/h/.carrier", home: "/h", exists: { _ in true }
    )
    #expect(groups[2].rows[0].problem == "The config file could not be read.")
}

@Test func theIdentityChoiceListsTheDefaultFirstThenTheProfiles() throws {
    let identity = EngineIdentity(config: settings(#"{"profiles":{"zed":{"kind":"gh"},"bot":{"kind":"gh"}},"orchestratorProfile":"gone"}"#))
    #expect(EngineIdentity.options(identity, bundle: english.bundle, locale: english.locale).map(\.title) == ["Author's identity", "bot", "zed", "gone"])
    #expect(EngineIdentity.options(identity, bundle: english.bundle, locale: english.locale).map(\.value) == [nil, "bot", "zed", "gone"])
    #expect(EngineIdentity.options(nil, bundle: english.bundle, locale: english.locale).map(\.title) == ["Author's identity"])
}

@Test func theDefaultIdentityReadsInSpanish() {
    #expect(EngineIdentity.options(nil, bundle: spanish.bundle, locale: spanish.locale).map(\.title) == ["Identidad del autor"])
}
