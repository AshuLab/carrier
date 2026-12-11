import Foundation
import Testing

@testable import CarrierCore

// The setup's draft (docs/adr/0088): the defaults it starts from (the table `fleet-defaults.json` is the host's too, written by its tests), what is missing, when Finish is allowed and the request it makes.

private struct DefaultsCase: Decodable {
    struct Account: Decodable { let name: String, harness: String }
    struct Expect: Decodable { let authorProvider, reviewerProvider, leadProvider, authorIdentity, reviewerIdentity, leadIdentity: String }
    let name: String
    let accounts: [Account]
    let bots: [String]
    let login: String?
    let expect: Expect
}

private func identity(_ text: String) -> FleetIdentity { text == "gh" ? .gh : .bot(String(text.dropFirst("forge:".count))) }

func facts(
    login: String? = "diego", bots: [String] = [], accounts: [String] = ["claude", "codex"], repos: [String] = ["acme/web", "acme/api"], config: FleetConfig = .notSet
) -> FleetFacts {
    FleetFacts(
        login: login, forge: EngineSetupRead.Forge(installed: true, registry: bots.isEmpty ? .none : .found, agents: bots.map { ForgeAgentsRead.Agent(name: $0) }),
        accounts: accounts.map { FleetAccount(name: $0, title: $0, harness: $0) }, repos: repos, config: config
    )
}

@Test func theDefaultsAreTheOnesOfTheTableTheHostsTestsShare() throws {
    let cases = try JSONDecoder().decode([DefaultsCase].self, from: Data(contentsOf: testPaths().fixtures.appendingPathComponent("fleet-defaults.json")))
    #expect(cases.count >= 8)
    for item in cases {
        let found = FleetFacts(
            login: item.login, forge: EngineSetupRead.Forge(installed: true, registry: .found, agents: item.bots.map { ForgeAgentsRead.Agent(name: $0) }),
            accounts: item.accounts.map { FleetAccount(name: $0.name, title: $0.name, harness: $0.harness) }
        )
        let draft = FleetDraft.defaults(found)
        let got = [
            draft.authorAccount, draft.reviewerAccount, draft.leadAccount, draft.idAuthor, draft.idReviewer, draft.idLead,
        ].map { String(describing: $0) }
        let want = [item.expect.authorProvider, item.expect.reviewerProvider, item.expect.leadProvider].map { "Optional(\"\($0)\")" }
            + [item.expect.authorIdentity, item.expect.reviewerIdentity, item.expect.leadIdentity].map { String(describing: identity($0)) }
        #expect(got == want, Comment(rawValue: item.name))
    }
}

@Test func theSetupOpensInBotsWhenTheRegistryHasABotAndInMeWhenItHasNone() {
    #expect(FleetDraft.defaults(facts()).mode == .me && FleetDraft.openingMode(facts(bots: ["nova"])) == .bots)
    #expect(FleetDraft.defaults(facts(bots: ["nova"])).mode == .bots)
}

@Test func meSignsEveryRoleAsThePersonEvenWhenThereAreBots() {
    let draft = FleetDraft.defaults(facts(bots: ["a", "b"]), mode: .me)
    #expect([draft.idAuthor, draft.idReviewer, draft.idLead] == [.gh, .gh, .gh] && draft.mode == .me)
    #expect(draft.sameIdentity)
}

@Test func choosingAnotherModeStartsTheIdentitiesAgainAndKeepsTheRest() {
    let found = facts(bots: ["a", "b"])
    var draft = FleetDraft.defaults(found, mode: .me)
    draft.repos = ["acme/web"]
    draft.lead = true
    draft.reviewerAccount = "claude"
    draft.choose(.bots, found)
    #expect(draft.mode == .bots && [draft.idAuthor, draft.idReviewer, draft.idLead] == [.bot("a"), .bot("b"), .bot("a")])
    #expect(draft.repos == ["acme/web"] && draft.lead && draft.reviewerAccount == "claude")
}

@Test func twoRolesOnOneIdentityAreSaidAndTheLeadSignsAsTheAuthorOnlyWhenItIsOnAndShares() {
    var draft = FleetDraft.defaults(facts(bots: ["a", "b"]))
    #expect(draft.sameIdentity == false)
    // the Lead is on the Author's bot by default, but says nothing while it is off
    #expect(draft.idLead == draft.idAuthor && draft.leadSignsAsAuthor == false)
    draft.lead = true
    #expect(draft.leadSignsAsAuthor)
    draft.idLead = .bot("b")
    #expect(draft.leadSignsAsAuthor == false)
    draft.idReviewer = .bot("a")
    #expect(draft.sameIdentity)
}

@Test func whatIsMissingIsAnIdentityTheHostCannotGiveAndNoRepositories() {
    var draft = FleetDraft.defaults(facts())
    #expect(draft.missing(facts()) == [.repos])
    draft.repos = ["acme/web"]
    #expect(draft.missing(facts()).isEmpty)
    #expect(draft.missing(facts(login: nil)) == [.identity])
    draft = FleetDraft.defaults(facts(login: nil, bots: ["a"]))
    draft.repos = ["acme/web"]
    // the Author is the bot and the Reviewer the login the host does not have
    #expect(draft.missing(facts(login: nil, bots: ["a"])) == [.identity])
    var two = FleetDraft.defaults(facts(login: nil, bots: ["a", "b"]))
    two.repos = ["acme/web"]
    #expect(two.missing(facts(login: nil, bots: ["a", "b"])).isEmpty)
    // the Lead's identity counts only while the Lead is on
    var lead = FleetDraft.defaults(facts(bots: ["a"]))
    lead.idLead = .bot("gone")
    #expect(lead.missing(facts(bots: ["a"])) == [.repos])
    lead.lead = true
    #expect(lead.missing(facts(bots: ["a"])) == [.identity, .repos])
}

@Test func finishNeedsAReadyAccountForEveryRoleThatIsOnAndNoMoreRepositoriesThanTheHostTakes() {
    let found = facts()
    var draft = FleetDraft.defaults(found)
    #expect(draft.canFinish(found))
    #expect(draft.canFinish(facts(accounts: [])) == false && FleetDraft.defaults(facts(accounts: [])).canFinish(facts(accounts: [])) == false)
    // the account chosen is no longer ready (the person signed out)
    #expect(draft.canFinish(facts(accounts: ["claude"])) == false)
    draft.lead = true
    draft.leadAccount = nil
    #expect(draft.canFinish(found) == false)
    draft.leadAccount = "claude"
    #expect(draft.canFinish(found))
    draft.repos = (0..<501).map { "acme/r\($0)" }
    #expect(draft.canFinish(found) == false && draft.request(found) == nil)
    draft.repos = Array(draft.repos.prefix(500))
    #expect(draft.canFinish(found))
}

@Test func theRequestCarriesTheChoicesAndTheLeadOnlyWhenItIsOn() throws {
    let found = facts(bots: ["nova"])
    var draft = FleetDraft.defaults(found)
    draft.repos = ["acme/web"]
    let request = try #require(draft.request(found))
    #expect(request == CreateEngineConfig(
        author: .init(identity: .bot("nova"), provider: "claude"), reviewer: .init(identity: .gh, provider: "codex"), leadReviewer: nil, repos: ["acme/web"]))
    draft.lead = true
    #expect(draft.request(found)?.leadReviewer == .init(identity: .bot("nova"), provider: "claude"))
}

@Test func afterTheFactsChangeWhatIsStillPossibleStaysAsChosen() {
    var draft = FleetDraft.defaults(facts(accounts: ["claude"]))
    draft.repos = ["acme/web", "acme/gone"]
    // the person signed in to Codex: the Reviewer moves to it, the Author stays; a project that went is dropped
    let later = facts(accounts: ["claude", "codex"], repos: ["acme/web"])
    let kept = draft.reconciled(with: later)
    #expect(kept.authorAccount == "claude" && kept.reviewerAccount == "claude" && kept.repos == ["acme/web"])
    draft.reviewerAccount = "gone"
    #expect(draft.reconciled(with: later).reviewerAccount == "codex")
    // a bot that left the registry gives way to the default of the mode
    var bots = FleetDraft.defaults(facts(bots: ["a", "b"]))
    bots.idReviewer = .bot("b")
    #expect(bots.reconciled(with: facts(bots: ["a"])).idReviewer == .gh && bots.reconciled(with: facts(bots: ["a", "b"])).idReviewer == .bot("b"))
}

@Test func theFactsAreMadeOfTheRepliesTheAppHolds() throws {
    let setup = try JSONDecoder().decode(EngineSetupRead.self, from: Data(contentsOf: testPaths().fixtures.appendingPathComponent("engine-get-setup.json")).dataOf("reply", "data"))
    let providers = try JSONDecoder().decode(HostProviders.self, from: Data(#"""
    {"accounts":[
      {"name":"claude","harness":"claude","found":true,"state":"ready"},
      {"name":"work","harness":"claude","displayName":"Work","found":true,"state":"unknown"},
      {"name":"codex","harness":"codex","found":true,"state":"signedOut"},
      {"name":"agy","harness":"agy","found":false,"state":"missing"}],
     "fileExists":true,"unadded":[],"servers":[]}
    """#.utf8))
    let found = FleetFacts(setup: setup, providers: providers, projects: [], config: .unasked)
    #expect(found.login == "diego" && found.bots == ["artanis-agent", "nova"] && found.forge.installed)
    #expect(found.accounts.map(\.name) == ["claude", "work"] && found.accounts.map(\.title) == ["claude", "Work"])
    #expect(found.config == .unknown && found.setupRead)
    let none = FleetFacts(setup: nil, providers: nil, projects: [], config: .unasked)
    #expect(none.login == nil && none.accounts.isEmpty && none.forge.registry == .unreadable && none.setupRead == false)
    #expect(found.offers(.gh) && found.offers(.bot("nova")) && found.offers(.bot("x")) == false && none.offers(.gh) == false)
}

extension Data {
    /// The JSON value at a path of keys, as data.
    func dataOf(_ keys: String...) throws -> Data {
        var value = try JSONSerialization.jsonObject(with: self)
        for key in keys { value = try #require((value as? [String: Any])?[key]) }
        return try JSONSerialization.data(withJSONObject: value)
    }
}
