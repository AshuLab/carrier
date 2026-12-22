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

private func carrierRow(_ programs: EnginePrograms) -> EngineRow { carrierProgramRow(programs, bundle: english.bundle, locale: english.locale) }
private func nodeRow(_ programs: EnginePrograms) -> EngineRow { nodeProgramRow(programs, bundle: english.bundle, locale: english.locale) }

@Test func programsSummaryShowsToolsAndFlagsWhatTheCarrierInUseNeeds() {
    let tools = [
        OnboardingToolRow(id: .git, status: .ready(OnboardingToolDetail(path: "/usr/bin/git", version: "2.47.1"))),
        OnboardingToolRow(id: .gh, status: .notSignedIn),
    ]
    let node = SetupSettings(node: "/usr/local/bin/node", path: "/usr/bin")
    // the executable inside the app runs with no Node.js: the summary does not name it and a missing one is no problem
    let executable = serverProgramsRowSummary(
        carrier: "/Applications/Carrier.app/Contents/Resources/engine/carrier", carrierRuns: true, carrierVersion: "0.32.0", setup: SetupSettings(), nodeVersion: nil, tools: tools
    )
    #expect(executable.needsAttention == false && executable.detail == "carrier 0.32.0 · git 2.47.1 · gh")
    // a script the person chose runs under node
    let script = serverProgramsRowSummary(carrier: "/work/main.ts", carrierRuns: true, carrierVersion: "0.32.0", setup: node, nodeVersion: "v26.12.0", tools: tools)
    #expect(script.needsAttention == false && script.detail == "carrier 0.32.0 · Node.js 26.12.0 · git 2.47.1 · gh")
    #expect(serverProgramsRowSummary(carrier: "/work/main.ts", carrierRuns: true, carrierVersion: nil, setup: node, nodeVersion: "v20.11.0", tools: tools).needsAttention)
    #expect(serverProgramsRowSummary(carrier: "/work/main.ts", carrierRuns: true, carrierVersion: nil, setup: SetupSettings(), nodeVersion: nil, tools: tools).needsAttention)
    // git is always needed
    let noGit = [OnboardingToolRow(id: .git, status: .missing), OnboardingToolRow(id: .gh, status: .missing)]
    #expect(serverProgramsRowSummary(carrier: "/Applications/Carrier.app/Contents/Resources/engine/carrier", carrierRuns: true, carrierVersion: nil, setup: SetupSettings(), nodeVersion: nil, tools: noGit).needsAttention)
}

@Test func theEngineInsideTheAppSaysSoAndAnOwnOneOffersGoingBackToIt() {
    let inside = carrierRow(programs(carrier: "/Applications/Carrier.app/Contents/Resources/engine/carrier", source: .embedded, hasEmbedded: true))
    #expect(inside.detail == "Inside this app · Version 1.4.2" && inside.offersDefault == nil)
    let own = carrierRow(programs(carrier: "/work/main.ts", source: .own, hasEmbedded: true))
    #expect(own.offersDefault == .embedded)
}

@Test func aNodeOlderThanTheEngineRunsOnSaysSoAndANewerOneDoesNot() {
    #expect(nodeRow(programs(nodeVersion: "v20.11.0")).problem == "Carrier needs Node.js 22 or newer")
    #expect(nodeRow(programs(nodeVersion: "v22.0.0")).problem == nil)
    #expect(nodeRow(programs(nodeVersion: "garbage")).problem == nil)
}

@Test func aScriptWithNoNodeIsNotAskedItsVersionSoItHasNoProblemOfItsOwn() {
    let row = carrierRow(programs(carrier: "/Users/me/carrier/main.ts", source: .own, version: nil, node: "", nodeVersion: nil))
    #expect(row.detail == "Your own carrier" && row.problem == nil)
}

@Test func theIdentityChoiceListsTheDefaultFirstThenTheProfiles() throws {
    let identity = EngineIdentity(config: settings(#"{"profiles":{"zed":{"kind":"gh"},"bot":{"kind":"gh"}},"orchestratorProfile":"gone"}"#))
    #expect(EngineIdentity.options(identity, bundle: english.bundle, locale: english.locale).map(\.title) == ["Same as the Author", "bot", "zed", "gone"])
    #expect(EngineIdentity.options(identity, bundle: english.bundle, locale: english.locale).map(\.value) == [nil, "bot", "zed", "gone"])
    #expect(EngineIdentity.options(nil, bundle: english.bundle, locale: english.locale).map(\.title) == ["Same as the Author"])
}

