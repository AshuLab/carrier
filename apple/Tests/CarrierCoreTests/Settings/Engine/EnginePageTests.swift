import Foundation
import Testing
@testable import CarrierCore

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
    let executable = serverProgramsRowSummary(
        carrier: "/Applications/Carrier.app/Contents/Resources/engine/carrier", carrierRuns: true, carrierVersion: "0.32.0", tools: oldNode, bundle: english.bundle, locale: english.locale
    )
    #expect(executable.needsAttention == false)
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

@Test func aScriptWithNoNodeIsNotAskedItsVersionSoItHasNoProblemOfItsOwn() {
    let row = rows(programs(carrier: "/Users/me/carrier/main.ts", source: .own, version: nil, node: "", nodeVersion: nil))[0]
    #expect(row.detail == "Your own carrier" && row.problem == nil)
}

@Test func theIdentityChoiceListsTheDefaultFirstThenTheProfiles() throws {
    let identity = EngineIdentity(config: settings(#"{"profiles":{"zed":{"kind":"gh"},"bot":{"kind":"gh"}},"orchestratorProfile":"gone"}"#))
    #expect(EngineIdentity.options(identity, bundle: english.bundle, locale: english.locale).map(\.title) == ["Same as the Author", "bot", "zed", "gone"])
    #expect(EngineIdentity.options(identity, bundle: english.bundle, locale: english.locale).map(\.value) == [nil, "bot", "zed", "gone"])
    #expect(EngineIdentity.options(nil, bundle: english.bundle, locale: english.locale).map(\.title) == ["Same as the Author"])
}

