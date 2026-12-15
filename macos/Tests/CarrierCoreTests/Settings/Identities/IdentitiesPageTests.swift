import Foundation
import Testing

@testable import CarrierCore

// The Identities page (docs/macos/settings-carrier.md#identities): every identity a role can sign as, the roles that sign as each (globally and as a
// repo's own role).

private let fixtureBots = forgeBots(agents: forgeRegistryAgents(fixtureForgeRegistry), bundle: english.bundle, locale: english.locale)

private func page(_ config: String = fixtureConfig, bots: ForgeBots = fixtureBots, failure: String? = nil) throws -> IdentitiesPage {
    try identitiesPage(config: settings(config), bots: bots, identityFailure: failure, bundle: english.bundle, locale: english.locale)
}

private func row(_ key: String, in page: IdentitiesPage) throws -> IdentityRow { try #require(page.rows.first { $0.id == key }) }

private func signs(_ row: IdentityRow) -> [String] { row.signsAs.map { $0.title(bundle: english.bundle, locale: english.locale) } }

@Test func theListIsTheBotsOfTheRegistryInTheirOrderAndThenTheGhLogin() throws {
    let found = try page()
    #expect(found.rows.map(\.id) == ["bot:acme-author", "bot:acme-reviewer", "bot:acme-lead", "bot:acme-seguridad-api", "bot:acme-spare", "gh"])
    #expect(found.rows.map { $0.title(bundle: english.bundle, locale: english.locale) } == ["acme-author", "acme-reviewer", "acme-lead", "acme-seguridad-api", "acme-spare", "Your gh login"])
    #expect(found.rows.map { $0.kind(bundle: english.bundle, locale: english.locale) } == Array(repeating: "A bot from Agent Forge", count: 5) + ["Your own account"])
    // the picture comes from the registry's App id: the ones that have none keep their initials
    #expect(found.rows.map(\.appId) == ["1000001", "1000002", nil, "1000003", nil, nil])
    #expect(found.rows.first?.appLine(bundle: english.bundle, locale: english.locale) == "GitHub App 1000001")
}

@Test func eachRoleIsAChipOfTheIdentityItSignsAsAndAnIdentityNoRoleUsesHasNone() throws {
    let found = try page()
    #expect(signs(try row("bot:acme-author", in: found)) == ["Author"])
    #expect(signs(try row("bot:acme-reviewer", in: found)) == ["Reviewer"])
    #expect(signs(try row("bot:acme-lead", in: found)) == ["Lead reviewer"])
    // the extra reviewers sign too: the fixture's Usabilidad works as the person's own login, and Seguridad API as its own bot
    #expect(try signs(row("bot:acme-seguridad-api", in: found)) == ["Seguridad API", "Rendimiento in acme/web"] && signs(row("gh", in: found)) == ["Usabilidad"])
    #expect(try row("bot:acme-spare", in: found).signsAs.isEmpty)
}

@Test func theLeadReviewerSignsOnlyWhileTheFileHasOne() throws {
    let config = fixtureConfig.replacingOccurrences(of: #""leadReviewer": {"profile": "acme-lead", "provider": "claude", "model": "claude-opus-5"}"#, with: "\"x\": 1")
    #expect(try page(config).rows.allSatisfy { $0.signsAs.allSatisfy { $0.slot != .lead } })
}

@Test func aRepoOwnRoleSignsAsItsOwnIdentityAndIsListedWithTheRepo() throws {
    let config = fixtureConfig
        .replacingOccurrences(of: #"{"name": "acme/api", "agents": {"reviewer": {"model": "gpt-5-mini"}}}"#, with: #"{"name": "acme/api", "agents": {"reviewer": {"profile": "acme-spare"}}}"#)
        .replacingOccurrences(of: #""acme-lead": {"kind": "forge", "agent": "acme-lead"}"#, with: #""acme-lead": {"kind": "forge", "agent": "acme-lead"}, "acme-spare": {"kind": "forge", "agent": "acme-spare"}"#)
    let found = try page(config)
    let spare = try row("bot:acme-spare", in: found)
    #expect(signs(spare) == ["Reviewer in acme/api"] && spare.signsAs.first?.repo == "acme/api" && spare.signsAs.first?.slot == .reviewer)
    // the global role is still the reviewer's identity everywhere else
    #expect(signs(try row("bot:acme-reviewer", in: found)) == ["Reviewer"])
}

@Test func theGhLoginIsWhicheverProfileOfKindGhARoleNames() throws {
    let config = #"{"profiles": {"me": {"kind": "gh"}, "other": {"kind": "gh"}}, "agents": {"author": {"profile": "me"}, "reviewer": {"profile": "other"}}, "repos": []}"#
    #expect(signs(try row("gh", in: page(config, bots: ForgeBots(names: [])))) == ["Author", "Reviewer"])
}

@Test func aProfileWhoseBotTheRegistryDoesNotHaveBelongsToNoIdentity() throws {
    let found = try page(fixtureConfig, bots: ForgeBots(names: ["acme-author"]))
    #expect(found.rows.map(\.id) == ["bot:acme-author", "gh"] && found.rows.allSatisfy { $0.id == "bot:acme-author" || $0.id == "gh" || $0.signsAs.isEmpty })
    // the extra reviewer whose bot is not there signs as nothing; Usabilidad, on the person's login, still does
    #expect(signs(try row("gh", in: found)) == ["Usabilidad"])
}

@Test func anExtraReviewerSignsAsItsIdentityGloballyAndAsARepoOwnOne() throws {
    let found = try page()
    let security = try row("bot:acme-seguridad-api", in: found)
    // the global reviewer and the repo's own, each with the repo it belongs to and where its link opens
    #expect(security.signsAs.map(\.slot) == [.extra(key: "seguridad-api"), .extra(key: "rendimiento")] && security.signsAs.map(\.repo) == [nil, "acme/web"])
    #expect(security.signsAs.map { $0.name } == ["Seguridad API", "Rendimiento"] && signs(security) == ["Seguridad API", "Rendimiento in acme/web"])
    #expect(security.signsAs.map(\.place) == [SettingsPlace(.roles, path: ["seguridad-api"]), SettingsPlace(.watching, path: ["acme/web"])])
    #expect(security.signsAs.map(\.id) == ["seguridad-api", "acme/web/rendimiento"])
}

@Test func aRepoOwnMapReplacesTheGlobalOneForWhoSignsWhereAndAnEmptyMapMeansNoExtraSigner() throws {
    let config = #"{"profiles": {"me": {"kind": "gh"}, "bot": {"kind": "forge", "agent": "acme-spare"}}, "agents": {"author": {"profile": "me"}, "extraReviewers": {"uno": {"type": "t", "name": "Uno", "profile": "bot"}}}, "repos": [{"name": "a/b", "agents": {"extraReviewers": {"dos": {"type": "t", "name": "Dos", "profile": "bot"}, "tres": {"type": "t", "name": "Tres", "profile": "me"}}}}, {"name": "c/d", "agents": {"extraReviewers": {}}}, {"name": "e/f"}]}"#
    let found = try page(config)
    let spare = try row("bot:acme-spare", in: found)
    #expect(spare.signsAs.map(\.id) == ["uno", "a/b/dos"])
    // the name falls back to the key while the entry has none
    #expect(IdentityRoleLink(slot: .extra(key: "uno")).title(bundle: english.bundle, locale: english.locale) == "uno")
    #expect(IdentityRoleLink(slot: .extra(key: "uno"), name: "", repo: "a/b").title(bundle: english.bundle, locale: english.locale) == "uno in a/b")
    #expect(IdentityRoleLink(slot: .reviewer, repo: "a/b").place == SettingsPlace(.watching, path: ["a/b", "reviewer"]) && IdentityRoleLink(slot: .lead).place == SettingsPlace(.roles, path: ["leadReviewer"]))
}

@Test func theRegistryNoteIsKeptWhenThereAreNoBotsAndTheGhLoginStays() throws {
    let found = try page(bots: forgeBots(agents: nil, bundle: english.bundle, locale: english.locale))
    #expect(found.rows.map(\.id) == ["gh"] && found.registryNote?.hasPrefix("No Agent Forge registry") == true)
}

@Test func aBotPageIsOnGitHubUnderItsNameAndTheGhLoginHasNone() throws {
    let found = try page()
    #expect(try row("bot:acme-author", in: found).gitHubURL?.absoluteString == "https://github.com/apps/acme-author")
    #expect(try row("gh", in: found).gitHubURL == nil)
    // a name that is not one GitHub accepts never reaches an address
    let odd = try page(#"{"profiles": {}, "agents": {}}"#, bots: ForgeBots(names: ["../evil", "Mixed-Case"]))
    #expect(try row("bot:../evil", in: odd).gitHubURL == nil && row("bot:Mixed-Case", in: odd).gitHubURL?.absoluteString == "https://github.com/apps/mixed-case")
}

@Test func aRoleKnowsItsIdentitiesKeyForTheWindowsHistory() {
    #expect(RoleIdentity.forge("acme-author").key == "bot:acme-author" && RoleIdentity.gh.key == "gh")
    #expect(RoleIdentity.missing.key == nil && RoleIdentity.unset.key == nil)
}

@Test func aFileThatIsNotAnObjectGivesNoPage() {
}

@Test func theRowsAndTheirWordsAreInSpanishToo() throws {
    let found = try identitiesPage(config: settings(fixtureConfig), bots: fixtureBots, bundle: spanish.bundle, locale: spanish.locale)
    let reviewer = try row("bot:acme-reviewer", in: found)
    #expect(reviewer.kind(bundle: spanish.bundle, locale: spanish.locale) == "Un bot de Agent Forge")
    #expect(try row("gh", in: found).title(bundle: spanish.bundle, locale: spanish.locale) == "Tu sesión de gh")
    #expect(SettingsPage.identities.title(bundle: spanish.bundle, locale: spanish.locale) == "Identidades")
}

// the group "Fleet reads GitHub as": the one row Identities writes, the profile Fleet's orchestrator acts as

@Test func theReadsAsGroupHasTheOneRowAndNoProblemWhenTheFileNamesADeclaredProfileOrNone() throws {
    let group = try page(#"{"profiles":{"zed":{"kind":"gh"},"bot":{"kind":"gh"}},"orchestratorProfile":"bot"}"#).readsAs
    #expect(group.id == "github-identity" && group.title == "Fleet reads GitHub as")
    #expect(group.rows.map(\.id) == [.orchestratorProfile] && group.rows[0].title == "Epics and labels" && group.rows[0].detail == "Reads epics and pull requests and changes their labels. Change it only if the Author’s account cannot see a repo")
    #expect(group.rows[0].problem == nil)
    #expect(try page("{}").readsAs.rows[0].problem == nil)
}

@Test func aProfileTheFileNamesButDoesNotDeclareIsAProblemOfTheRowAndARefusedSaveIsToo() throws {
    let json = #"{"profiles":{"bot":{"kind":"gh"}},"orchestratorProfile":"gone"}"#
    #expect(try page(json).readsAs.rows[0].problem == "“gone” is not one of your identities; it is kept until you pick another")
    #expect(try page(json, failure: "The config file could not be read.").readsAs.rows[0].problem == "The config file could not be read.")
}

@Test func theReadsAsGroupIsSaidInSpanish() throws {
    let group = try identitiesPage(config: settings(#"{"profiles":{"bot":{"kind":"gh"}},"orchestratorProfile":"gone"}"#), bots: fixtureBots, bundle: spanish.bundle, locale: spanish.locale).readsAs
    #expect(group.title == "Fleet lee GitHub como" && group.rows[0].title == "Epics y etiquetas" && group.rows[0].detail == "Lee epics y pull requests y cambia sus etiquetas. Cámbiala solo si la cuenta del Autor no ve un repositorio")
    #expect(group.rows[0].problem == "“gone” no es una de tus identidades; se conserva hasta que elijas otra")
}
