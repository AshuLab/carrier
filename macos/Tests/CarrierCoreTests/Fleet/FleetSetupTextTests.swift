import Foundation
import Testing

@testable import CarrierCore

// What the setup says: names, the summary and its lead, the notice of each outcome of Finish, and the words of Start Fleet's item, in both languages.

private func en(_ draft: FleetDraft, _ found: FleetFacts) -> [FleetSummaryRow] { draft.summary(found, bundle: english.bundle, locale: english.locale) }

@Test func anIdentityIsNamedByItsLoginOrItsBotAndAMenuOffersTheAppId() {
    let found = FleetFacts(
        login: "diego", forge: EngineSetupRead.Forge(installed: true, registry: .found, agents: [ForgeAgentsRead.Agent(name: "nova", appId: "4854138"), ForgeAgentsRead.Agent(name: "atlas")]))
    #expect(found.name(of: .gh) == "diego" && found.name(of: .bot("nova")) == "nova" && FleetFacts().name(of: .gh) == "gh")
    #expect(found.option(.gh, bundle: english.bundle, locale: english.locale) == "Me · diego")
    #expect(FleetFacts().option(.gh, bundle: english.bundle, locale: english.locale) == "Me · no gh login found")
    #expect(found.option(.bot("nova"), bundle: english.bundle, locale: english.locale) == "nova · GitHub App 4854138")
    #expect(found.option(.bot("atlas"), bundle: english.bundle, locale: english.locale) == "atlas")
    #expect(found.option(.gh, bundle: spanish.bundle, locale: spanish.locale).hasPrefix("Yo"))
}

@Test func theListOfIdentitiesSaysWhichRolesEachSigns() {
    var draft = FleetDraft(mode: .bots, idAuthor: .gh, idReviewer: .bot("nova"), idLead: .bot("nova"), lead: false)
    func roles(_ id: FleetIdentity) -> String { draft.roles(of: id, bundle: english.bundle, locale: english.locale) }
    #expect(roles(.gh) == "Author" && roles(.bot("nova")) == "Reviewer" && roles(.bot("atlas")) == "No role")
    draft.lead = true
    #expect(roles(.bot("nova")) == "Reviewer, Lead reviewer")
}

@Test func theSummaryMarksWhatIsInOrderAndSaysWhatIsMissing() {
    let found = facts(login: "diego", accounts: ["claude", "codex"])
    var draft = FleetDraft.defaults(found)
    var rows = en(draft, found)
    #expect(rows.map(\.title) == ["GitHub identity", "Providers", "Repositories"])
    #expect(rows.map(\.ready) == [true, true, false])
    #expect(rows[0].detail == "Acts as diego" && rows[1].detail == "Author on claude, Reviewer on codex" && rows[2].detail == "None chosen yet")
    #expect(draft.summaryLead(found, bundle: english.bundle, locale: english.locale) == "No repository to watch yet.")
    draft.repos = ["acme/web", "acme/api"]
    draft.lead = true
    rows = en(draft, found)
    #expect(rows.map(\.title) == ["GitHub identity", "Providers", "Lead reviewer", "Repositories"])
    #expect(rows[2].detail == "Last review on claude" && rows[3].detail == "Watching 2 repositories")
    #expect(draft.summaryLead(found, bundle: english.bundle, locale: english.locale) == "Review your choices; Fleet stays stopped until you start it.")
}

@Test func theSummaryOfTwoBotsNamesEachRoleAndOfNoLoginAndNoAccountSaysSo() {
    let found = facts(login: nil, bots: ["nova", "atlas"], accounts: [])
    var draft = FleetDraft.defaults(found)
    draft.lead = true
    let rows = en(draft, found)
    #expect(rows[0].detail == "Author as nova, Reviewer as atlas" && rows[0].ready)
    #expect(rows[1].ready == false && rows[1].detail == "No provider is signed in" && rows.contains { $0.title == "Lead reviewer" } == false)
    #expect(draft.summaryLead(found, bundle: english.bundle, locale: english.locale) == "Sign in to a provider first.")
    let alone = facts(login: nil, accounts: ["claude"])
    #expect(en(FleetDraft.defaults(alone), alone)[0] == FleetSummaryRow(title: "GitHub identity", detail: "Needs a gh login", ready: false))
}

@Test func theLeadRowOfTheBotsModeNamesTheIdentityItSignsAs() {
    let found = facts(login: "diego", bots: ["nova", "atlas"], accounts: ["claude", "codex"])
    var draft = FleetDraft.defaults(found)
    draft.lead = true
    #expect(en(draft, found).first { $0.title == "Lead reviewer" }?.detail == "Last review on claude · as nova")
}

@Test func theProvidersStepWaitsForAnAccountAndEveryOtherStepContinues() {
    for step in [FleetStep.who, .ids, .repos, .summary] { #expect(step.canContinue(facts(accounts: []))) }
    #expect(FleetStep.providers.canContinue(facts(accounts: [])) == false && FleetStep.providers.canContinue(facts(accounts: ["claude"])))
}

@Test func eachOutcomeOfFinishBecomesANoticeOrNone() {
    func notice(_ outcome: FleetCreateOutcome) -> FleetNotice? { fleetNotice(outcome, bundle: english.bundle, locale: english.locale) }
    #expect(notice(.created(.notRunning)) == nil)
    #expect(notice(.alreadySetUp)?.title == "Fleet is already set up")
    let refused = notice(.refused(path: "repos[0]", problem: "notAProject", Refusal(code: "config.problem", params: ["path": .string("repos[0]"), "problem": .string("notAProject")], text: "x")))
    #expect(refused?.title == "Fleet wasn’t set up" && refused?.failed == false && refused?.detail.hasSuffix("Nothing was written.") == true)
    #expect(refused?.detail.contains("repos[0]") == true)
    #expect(notice(.hostOlder)?.title == sessionsHostRestartNotice(bundle: english.bundle, locale: english.locale).title)
    let failed = notice(.failed(.hostNotAnswering))
    #expect(failed?.failed == true && failed?.detail == "The sessions service is not answering")
}

@Test func theOutcomeOfFinishIsToldInSpanishToo() {
    let refused = fleetNotice(.refused(path: "repos[0]", problem: "x", .words("no")), bundle: spanish.bundle, locale: spanish.locale)
    #expect(refused?.title == "Fleet no se configuró" && refused?.detail == "no No se escribió nada.")
}

@Test func theInvalidFileSaysWhyWhenTheHostDid() {
    let reason = Refusal(code: "config.problem", params: ["path": .string("engine.json"), "problem": .string("notJson")], text: "x")
    let said = fleetInvalidDetail(.failed(reason), bundle: english.bundle, locale: english.locale)
    #expect(said.hasSuffix("It keeps the last good ones.") && said.contains("engine.json"))
    #expect(fleetInvalidDetail(.unasked, bundle: english.bundle, locale: english.locale) == "It keeps the last good ones.")
}

@Test func theStartItemIsEnabledOnlyWhenStoppedAndNothingIsInItsWay() {
    func item(_ fleet: FleetState, _ connection: ConnectionState = .stopped, starting: Bool = false) -> (title: String, enabled: Bool) {
        fleetStartMenuState(connection: connection, fleet: fleet, starting: starting, bundle: english.bundle, locale: english.locale)
    }
    #expect(item(.stoppedReady) == ("Start Fleet", true))
    #expect(item(.stoppedReady, starting: true) == ("Starting Fleet…", false))
    #expect(item(.stoppedReady, .incompatible(update: nil)).enabled == false)
    #expect(item(.notSet) == ("Start Fleet (not set up)", false))
    #expect(item(.invalid) == ("Start Fleet (settings can’t be read)", false))
    #expect(item(.stoppedMissing([.identity, .repos, .tool("node")])) == ("Start Fleet (missing: GitHub identity, repositories, node)", false))
    #expect(item(.running).enabled == false && item(.attention).enabled == false)
}

@Test func theStartItemSaysItsStateInSpanish() {
    func item(_ fleet: FleetState, starting: Bool = false) -> String {
        fleetStartMenuState(connection: .stopped, fleet: fleet, starting: starting, bundle: spanish.bundle, locale: spanish.locale).title
    }
    #expect(item(.stoppedReady) == "Iniciar Fleet" && item(.stoppedReady, starting: true) == "Iniciando Fleet…")
    #expect(item(.notSet) == "Iniciar Fleet (sin configurar)")
    #expect(item(.stoppedMissing([.repos, .tool("node")])) == "Iniciar Fleet (falta: repositorios, node)")
}

@Test func theMissingSentenceIsForWhatTheSetupCanFixAndNotForAProgram() {
    #expect(fleetMissingSentence(.identity, bundle: english.bundle, locale: english.locale) == "No GitHub identity yet")
    #expect(fleetMissingSentence(.repos, bundle: english.bundle, locale: english.locale) == "No repository to watch yet")
    #expect(fleetMissingSentence(.tool("node")) == nil)
    #expect(fleetMissingPage(.identity) == .identities && fleetMissingPage(.repos) == .watching && fleetMissingPage(.tool("node")) == nil)
}

@Test func theRowsBadgeAndSlotsFollowTheState() {
    let snapshot = PanelSnapshot(now: 0, slots: .init(busy: 1, total: 3), queue: [], epics: [], startedAt: 0, repos: 1, nextCheckAt: nil, problem: nil, paused: false, done: [])
    #expect(FleetState.notSet.card(.stopped, lastTotal: 3).slots == nil && FleetState.notSet.card(.stopped).kind == .stopped && FleetState.notSet.card(nil).kind == .connecting)
    #expect(FleetState.stoppedReady.card(.stopped, lastTotal: 3).slots?.total == 3)
    #expect(FleetState.running.card(.running(snapshot)).slots?.busy == 1 && FleetState.running.card(.running(snapshot)).kind == .running)
    #expect(FleetState.invalid.card(.stopped, lastTotal: 3) == CarrierCardState(kind: .problem, slots: nil))
}

@Test func aDraftNobodyTouchedStartsAgainFromTheNewFactsAndATouchedOneKeepsWhatIsPossible() {
    let before = facts(login: "diego", bots: [], accounts: ["claude"])
    let after = facts(login: "diego", bots: ["nova"], accounts: ["claude", "codex"], repos: ["acme/web"])
    let draft = FleetDraft.defaults(before)
    #expect(draft.mode == .me)
    #expect(draft.following(after, touched: false) == FleetDraft.defaults(after) && draft.following(after, touched: false).mode == .bots)
    var chosen = draft
    chosen.repos = ["acme/web", "acme/gone"]
    #expect(chosen.following(after, touched: true).mode == .me && chosen.following(after, touched: true).repos == ["acme/web"])
}
